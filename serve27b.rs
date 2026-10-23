use recipe::*;
use std::io::{BufRead, BufReader, Read, Write};
use std::net::{TcpListener, TcpStream};

#[derive(Debug, Clone)]
enum Json {
	Null,
	Bool(bool),
	Number(f64),
	Text(String),
	List(Vec<Json>),
	Object(Vec<(String, Json)>),
}

fn parse(text: &[u8], at: &mut usize) -> Option<Json> {
	while *at < text.len() && text[*at].is_ascii_whitespace() {
		*at += 1;
	}
	match *text.get(*at)? {
		b'{' => {
			*at += 1;
			let mut fields = Vec::new();
			loop {
				while *at < text.len() && (text[*at].is_ascii_whitespace() || text[*at] == b',') {
					*at += 1;
				}
				if *text.get(*at)? == b'}' {
					*at += 1;
					return Some(Json::Object(fields));
				}
				let Json::Text(key) = parse(text, at)? else { return None };
				while *at < text.len() && (text[*at].is_ascii_whitespace() || text[*at] == b':') {
					*at += 1;
				}
				fields.push((key, parse(text, at)?));
			}
		}
		b'[' => {
			*at += 1;
			let mut items = Vec::new();
			loop {
				while *at < text.len() && (text[*at].is_ascii_whitespace() || text[*at] == b',') {
					*at += 1;
				}
				if *text.get(*at)? == b']' {
					*at += 1;
					return Some(Json::List(items));
				}
				items.push(parse(text, at)?);
			}
		}
		b'"' => {
			*at += 1;
			let mut bytes = Vec::new();
			while *text.get(*at)? != b'"' {
				if text[*at] == b'\\' {
					*at += 1;
					match *text.get(*at)? {
						b'n' => bytes.push(b'\n'),
						b't' => bytes.push(b'\t'),
						b'r' => bytes.push(b'\r'),
						b'b' => bytes.push(8),
						b'f' => bytes.push(12),
						b'u' => {
							let hex = std::str::from_utf8(text.get(*at + 1..*at + 5)?).ok()?;
							let mut code = u32::from_str_radix(hex, 16).ok()?;
							*at += 4;
							if (0xD800..0xDC00).contains(&code) && text.get(*at + 1) == Some(&b'\\') && text.get(*at + 2) == Some(&b'u') {
								let low = u32::from_str_radix(std::str::from_utf8(text.get(*at + 3..*at + 7)?).ok()?, 16).ok()?;
								code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00);
								*at += 6;
							}
							let mut buffer = [0_u8; 4];
							bytes.extend_from_slice(char::from_u32(code).unwrap_or('\u{FFFD}').encode_utf8(&mut buffer).as_bytes());
						}
						other => bytes.push(other),
					}
				} else {
					bytes.push(text[*at]);
				}
				*at += 1;
			}
			*at += 1;
			Some(Json::Text(String::from_utf8_lossy(&bytes).into_owned()))
		}
		b't' if text[*at..].starts_with(b"true") => { *at += 4; Some(Json::Bool(true)) }
		b'f' if text[*at..].starts_with(b"false") => { *at += 5; Some(Json::Bool(false)) }
		b'n' if text[*at..].starts_with(b"null") => { *at += 4; Some(Json::Null) }
		_ => {
			let start = *at;
			while *at < text.len() && (text[*at].is_ascii_digit() || b"+-.eE".contains(&text[*at])) {
				*at += 1;
			}
			std::str::from_utf8(&text[start..*at]).ok()?.parse().ok().map(Json::Number)
		}
	}
}

fn field<'a>(object: &'a Json, key: &str) -> Option<&'a Json> {
	match object {
		Json::Object(fields) => fields.iter().find(|(name, _)| name == key).map(|(_, value)| value),
		_ => None,
	}
}

fn quote(text: &str) -> String {
	let mut out = String::from("\"");
	for character in text.chars() {
		match character {
			'"' => out.push_str("\\\""),
			'\\' => out.push_str("\\\\"),
			'\n' => out.push_str("\\n"),
			'\r' => out.push_str("\\r"),
			'\t' => out.push_str("\\t"),
			character if (character as u32) < 0x20 => out.push_str(&format!("\\u{:04x}", character as u32)),
			character => out.push(character),
		}
	}
	out.push('"');
	out
}

fn reply(stream: &mut TcpStream, status: &str, content_type: &str, body: &str) {
	let _ = write!(stream, "HTTP/1.1 {status}\r\nContent-Type: {content_type}\r\nContent-Length: {}\r\nConnection: close\r\nAccess-Control-Allow-Origin: *\r\n\r\n{body}", body.len());
}

fn main() {
	let path = std::env::var("MODEL").unwrap();
	let name = std::env::var("NAME").unwrap_or_else(|_| "recipe-qwen3.8-27b-iq2xxs".to_owned());
	let address = std::env::var("ADDRESS").unwrap_or_else(|_| "0.0.0.0:18480".to_owned());
	let positions = std::env::var("POSITIONS").map_or(2048, |value| value.parse::<usize>().unwrap());
	let file = recipe.gguf(path.as_str());
	let coder = file.tokenizer();
	let placed = file.model().place(positions, &[]);
	let stop = coder.stop_ids();
	eprintln!("serving {name} on {address}, split={:?}, positions={positions}", placed.split());
	let listener = TcpListener::bind(&address).unwrap();
	let served = std::sync::atomic::AtomicU64::new(0);
	let decoding = std::sync::Mutex::new(());
	let handle = |mut stream: TcpStream| {
		let mut reader = BufReader::new(stream.try_clone().unwrap());
		let mut request_line = String::new();
		if reader.read_line(&mut request_line).is_err() {
			return;
		}
		let mut length = 0_usize;
		loop {
			let mut line = String::new();
			if reader.read_line(&mut line).unwrap_or(0) == 0 || line == "\r\n" || line == "\n" {
				break;
			}
			if let Some((key, value)) = line.split_once(':') && key.eq_ignore_ascii_case("content-length") {
				length = value.trim().parse().unwrap_or(0);
			}
		}
		let mut body = vec![0_u8; length];
		let _ = reader.read_exact(&mut body);
		let target = request_line.split_whitespace().nth(1).unwrap_or("/").to_owned();
		let method = request_line.split_whitespace().next().unwrap_or("").to_owned();
		match (method.as_str(), target.as_str()) {
			("OPTIONS", _) => reply(&mut stream, "204 No Content", "text/plain", ""),
			("GET", "/") | ("GET", "/v1") => reply(&mut stream, "200 OK", "text/plain", &format!("{name}\nRecipe model server. GET /health, GET /v1/models, POST /v1/chat/completions (OpenAI format, one decode at a time).\n")),
			("GET", "/health") => reply(&mut stream, "200 OK", "text/plain", "ok"),
			("GET", "/v1/models") => reply(&mut stream, "200 OK", "application/json", &format!("{{\"object\":\"list\",\"data\":[{{\"id\":{},\"object\":\"model\",\"owned_by\":\"recipe\"}}]}}", quote(&name))),
			("POST", "/v1/chat/completions") => {
				let mut at = 0;
				let Some(request) = parse(&body, &mut at) else {
					reply(&mut stream, "400 Bad Request", "application/json", "{\"error\":{\"message\":\"invalid JSON\"}}");
					return;
				};
				let mut messages = Vec::new();
				if let Some(Json::List(items)) = field(&request, "messages") {
					for item in items {
						let role = match field(item, "role") { Some(Json::Text(text)) => text.clone(), _ => "user".to_owned() };
						let content = match field(item, "content") {
							Some(Json::Text(text)) => text.clone(),
							Some(Json::List(parts)) => parts.iter().filter_map(|part| match field(part, "text") { Some(Json::Text(text)) => Some(text.as_str()), _ => None }).collect::<Vec<_>>().join(""),
							_ => String::new(),
						};
						messages.push((role, content));
					}
				}
				let pairs = messages.iter().map(|(role, content)| (role.as_str(), content.as_str())).collect::<Vec<_>>();
				let Ok(prompt_text) = coder.prompt(&pairs, true) else {
					reply(&mut stream, "400 Bad Request", "application/json", "{\"error\":{\"message\":\"chat template rejected the messages\"}}");
					return;
				};
				let prompt = coder.encode(&prompt_text);
				let wanted = match field(&request, "max_tokens").or_else(|| field(&request, "max_completion_tokens")) { Some(Json::Number(value)) => *value as usize, _ => 256 };
				let room = positions.saturating_sub(prompt.len() + 8);
				if room == 0 {
					reply(&mut stream, "400 Bad Request", "application/json", &format!("{{\"error\":{{\"message\":\"prompt of {} tokens does not fit {positions} positions\"}}}}", prompt.len()));
					return;
				}
				let budget = wanted.clamp(1, room);
				let temperature = match field(&request, "temperature") { Some(Json::Number(value)) => *value, _ => 0.0 };
				let mut sampler = recipe.sampler().temperature(temperature);
				let generation = { let _turn = decoding.lock().unwrap(); placed.decode(&prompt, &mut sampler, &stop, budget) };
				let mut ids = generation.ids[prompt.len()..].to_vec();
				let finished = ids.last().is_some_and(|id| stop.contains(id));
				if finished {
					ids.pop();
				}
				let text = coder.decode(&ids);
				let id = served.fetch_add(1, std::sync::atomic::Ordering::Relaxed) + 1;
				let content = quote(&text);
				let finish = if finished { "stop" } else { "length" };
				let usage = format!("\"usage\":{{\"prompt_tokens\":{},\"completion_tokens\":{},\"total_tokens\":{}}}", prompt.len(), ids.len(), prompt.len() + ids.len());
				let streaming = matches!(field(&request, "stream"), Some(Json::Bool(true)));
				if streaming {
					let chunk = format!("data: {{\"id\":\"chatcmpl-{id}\",\"object\":\"chat.completion.chunk\",\"model\":{},\"choices\":[{{\"index\":0,\"delta\":{{\"role\":\"assistant\",\"content\":{content}}},\"finish_reason\":null}}]}}\n\ndata: {{\"id\":\"chatcmpl-{id}\",\"object\":\"chat.completion.chunk\",\"model\":{},\"choices\":[{{\"index\":0,\"delta\":{{}},\"finish_reason\":\"{finish}\"}}]}}\n\ndata: [DONE]\n\n", quote(&name), quote(&name));
					reply(&mut stream, "200 OK", "text/event-stream", &chunk);
				} else {
					let answer = format!("{{\"id\":\"chatcmpl-{id}\",\"object\":\"chat.completion\",\"model\":{},\"choices\":[{{\"index\":0,\"message\":{{\"role\":\"assistant\",\"content\":{content}}},\"finish_reason\":\"{finish}\"}}],{usage}}}", quote(&name));
					reply(&mut stream, "200 OK", "application/json", &answer);
				}
				eprintln!("request {id}: prompt {} tokens, {} generated, {:.2} tok/s decode, {:.2} tok/s prompt", prompt.len(), ids.len(), ids.len() as f64 / generation.generation_seconds, prompt.len() as f64 / generation.prefill_seconds);
			}
			_ => reply(&mut stream, "404 Not Found", "application/json", "{\"error\":{\"message\":\"not found\"}}"),
		}
	};
	let handle = &handle;
	std::thread::scope(|scope| {
		for stream in listener.incoming() {
			let Ok(stream) = stream else { continue };
			scope.spawn(move || handle(stream));
		}
	});
}

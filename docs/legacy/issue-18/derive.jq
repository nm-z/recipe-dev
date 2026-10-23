capture("barrier_rows (?<rows>[^\\n]*)").rows | fromjson as $rows
| if ($rows | length) != 31 then error("Expected 31 executed decode rows") else
  {steps: ($rows | length),
   barriers_per_step: ([$rows[][1]] | add / length),
   wait_us_per_step: ([$rows[][2]] | add / length / 1000),
   probe_us_per_step: ([$rows[][3]] | add / length / 1000),
   head_us_per_step: ([$rows[][4]] | add / length / 1000),
   gpu_us_per_step: ([$rows[][5]] | add / length / 1000)}
  end

#include <dlfcn.h>
#include <stdio.h>
int main(void){void*h=dlopen("./kernel.so",RTLD_NOW);if(!h){printf("dlopen: %s\n",dlerror());return 1;}int(*f)(void)=(int(*)(void))dlsym(h,"recipe_kernel");if(!f){printf("dlsym: %s\n",dlerror());return 1;}printf("recipe_kernel() = %d\n",f());return 0;}

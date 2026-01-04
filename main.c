// main.c
#include <stdio.h>
#include <dlfcn.h>
#include <stdlib.h>

// 声明外部函数来访问 static 变量
extern int* get_static_var_addr(void);
extern int get_static_var_value(void);
extern void set_static_var_value(int value);

int main() {
    printf("=== Testing static variable behavior ===\n\n");
    
    // 在主程序中打印 static 变量
    printf("[Main Program] Initial static_var value: %d\n", get_static_var_value());
    printf("[Main Program] static_var address: %p\n", (void*)get_static_var_addr());
    
    // 修改 static 变量的值
    set_static_var_value(200);
    printf("[Main Program] After modification, static_var value: %d\n", get_static_var_value());
    
    printf("\n--- Loading dynamic library ---\n\n");
    
    // 使用 dlopen 动态加载动态库
    void* handle = dlopen("./libdynamic.so", RTLD_LAZY);
    if (!handle) {
        fprintf(stderr, "Error loading library: %s\n", dlerror());
        return 1;
    }
    
    // 获取动态库中的函数指针
    typedef void (*print_func_t)(void);
    print_func_t print_func = (print_func_t)dlsym(handle, "print_static_var_from_lib");
    
    if (!print_func) {
        fprintf(stderr, "Error finding symbol: %s\n", dlerror());
        dlclose(handle);
        return 1;
    }
    
    // 调用动态库中的函数
    print_func();
    
    printf("\n[Main Program] After lib call, static_var value: %d\n", get_static_var_value());
    
    // 关闭动态库
    dlclose(handle);
    
    printf("\n=== Test completed ===\n");
    return 0;
}

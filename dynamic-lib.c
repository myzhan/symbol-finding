// dynamic-lib.c
#include <stdio.h>

// 声明外部函数来访问 static 变量
extern int* get_static_var_addr(void);
extern int get_static_var_value(void);

// 动态库中的函数，打印 static 变量
void print_static_var_from_lib(void) {
    printf("[Dynamic Lib] static_var value: %d\n", get_static_var_value());
    printf("[Dynamic Lib] static_var address: %p\n", (void*)get_static_var_addr());
}

// static-vars.c
// 定义一个 static 变量
static int static_var = 100;

// 提供函数来获取 static 变量的地址
int* get_static_var_addr(void) {
    return &static_var;
}

// 提供函数来获取 static 变量的值
int get_static_var_value(void) {
    return static_var;
}

// 提供函数来设置 static 变量的值
void set_static_var_value(int value) {
    static_var = value;
}

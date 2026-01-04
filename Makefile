# Makefile for testing static variable behavior with different compilers

# 默认使用 gcc，可以通过 make CC=icx-cc 切换到 Intel 编译器
CC ?= gcc
AR ?= ar

# 编译选项
CFLAGS = -Wall -fPIC
LDFLAGS = -ldl -Wl,-E

# LTO 选项
LTO_FLAGS ?= -flto=auto
# 目标文件
STATIC_OBJ = static-vars.o
STATIC_LIB = libstaticvars.a
DYNAMIC_LIB_OBJ = dynamic-lib.o
DYNAMIC_LIB = libdynamic.so
MAIN_OBJ = main.o
MAIN_PROG = test_static
MAIN_PROG_LTO = test_static_lto

.PHONY: all clean normal lto help

# 默认目标：普通编译
all: normal

# 帮助信息
help:
	@echo "Usage:"
	@echo "  make              - 普通编译 (默认使用 gcc)"
	@echo "  make lto          - 开启 LTO 编译"
	@echo "  make CC=icx-cc       - 使用 Intel 编译器进行普通编译"
	@echo "  make CC=icx-cc lto   - 使用 Intel 编译器进行 LTO 编译"
	@echo "  make clean        - 清理所有生成的文件"
	@echo ""
	@echo "Examples:"
	@echo "  make                    # gcc 普通编译"
	@echo "  make lto                # gcc LTO 编译"
	@echo "  make CC=icx-cc             # Intel 编译器普通编译"
	@echo "  make CC=icx-cc lto         # Intel 编译器 LTO 编译"

# 普通编译
normal: $(MAIN_PROG)
	@echo ""
	@echo "=== Normal compilation completed with $(CC) ==="
	@echo "Run: ./$(MAIN_PROG)"

# LTO 编译
lto: CFLAGS += $(LTO_FLAGS)
lto: LDFLAGS += $(LTO_FLAGS)
lto: $(MAIN_PROG_LTO)
	@echo ""
	@echo "=== LTO compilation completed with $(CC) ==="
	@echo "Run: ./$(MAIN_PROG_LTO)"

# 普通编译：编译 static-vars.o
$(STATIC_OBJ): static-vars.c
	$(CC) $(CFLAGS) -c $< -o $@

# 普通编译：创建静态库
$(STATIC_LIB): $(STATIC_OBJ)
	$(AR) rcs $@ $^

# 普通编译：编译 dynamic-lib.o 并链接成动态库（静态链接 libstaticvars.a）
$(DYNAMIC_LIB_OBJ): dynamic-lib.c
	$(CC) $(CFLAGS) -c $< -o $@

$(DYNAMIC_LIB): $(DYNAMIC_LIB_OBJ) $(STATIC_LIB)
	$(CC) -shared -o $@ $(DYNAMIC_LIB_OBJ) -L. -lstaticvars

# 普通编译：编译 main.o 并链接主程序
$(MAIN_OBJ): main.c
	$(CC) $(CFLAGS) -c $< -o $@

$(MAIN_PROG): $(MAIN_OBJ) $(STATIC_OBJ) $(DYNAMIC_LIB)
	$(CC) -o $@ $(MAIN_OBJ) $(STATIC_OBJ) $(LDFLAGS)

# LTO 编译：使用不同的目标文件名
static-vars-lto.o: static-vars.c
	$(CC) $(CFLAGS) -c $< -o $@

libstaticvars-lto.a: static-vars-lto.o
	ar rcs $@ $^

dynamic-lib-lto.o: dynamic-lib.c
	$(CC) $(CFLAGS) -c $< -o $@

libdynamic-lto.so: dynamic-lib-lto.o libstaticvars-lto.a
	$(CC) $(CFLAGS) -shared -o $@ dynamic-lib-lto.o -L. -lstaticvars-lto

main-lto.o: main.c
	$(CC) $(CFLAGS) -c $< -o $@

$(MAIN_PROG_LTO): main-lto.o static-vars-lto.o libdynamic-lto.so
	$(CC) $(CFLAGS) -o $@ main-lto.o static-vars-lto.o $(LDFLAGS)
	@mv libdynamic-lto.so libdynamic.so

# 清理
clean:
	rm -f *.o *.a *.so $(MAIN_PROG) $(MAIN_PROG_LTO)
	@echo "Cleaned all generated files"

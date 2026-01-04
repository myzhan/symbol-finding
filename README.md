# Static Variable Behavior Test

这个项目用于验证不同编译器（GCC 和 Intel 编译器）对 static 变量的处理差异，特别是在 LTO（Link Time Optimization）模式下的行为。

## 📁 项目结构

```
.
├── static-vars.c      # 定义 static 变量及其访问函数
├── dynamic-lib.c      # 动态库源码，引用 static-vars.c 并打印 static 变量
├── main.c             # 主程序，打印 static 变量并通过 dlopen 加载动态库
├── Makefile           # 编译脚本
└── README.md          # 本文档
```

### 代码说明

**static-vars.c**
- 定义了一个 `static int static_var = 100;`
- 提供三个函数访问该变量：
  - `get_static_var_addr()` - 获取变量地址
  - `get_static_var_value()` - 获取变量值
  - `set_static_var_value()` - 设置变量值

**main.c**
- 主程序链接 `static-vars.o`，可以直接访问 static 变量
- 修改 static 变量的值为 200
- 使用 `dlopen()` 动态加载 `libdynamic.so`
- 观察动态库中看到的 static 变量值和地址

**dynamic-lib.c**
- 编译为动态库 `libdynamic.so`
- 静态链接了 `libstaticvars.a`（包含 static-vars.o）
- 提供 `print_static_var_from_lib()` 函数打印 static 变量

## 🔨 编译方式

### 使用 GCC

```bash
# 普通编译
make

# LTO 编译
make lto
```

### 使用 Intel 编译器

```bash
# 普通编译
make CC=icx-cc

# LTO 编译
make CC=icx-cc lto
```

## 🚀 运行

```bash
# 普通编译版本
./test_static

# LTO 编译版本
./test_static_lto
```

## 🧹 清理

```bash
make clean
```

## 📊 实验结果

### Intel icx-cc + LTO

```
=== Testing static variable behavior ===

[Main Program] Initial static_var value: 100
[Main Program] static_var address: 0x404048
[Main Program] After modification, static_var value: 200

--- Loading dynamic library ---

[Dynamic Lib] static_var value: 100          ← 仍然是初始值！
[Dynamic Lib] static_var address: 0x7ae0e2454010  ← 不同的地址！

[Main Program] After lib call, static_var value: 200
```

**关键发现：** 主程序和动态库各自维护了独立的 `static_var` 副本，完全隔离。

### GCC + LTO

```
=== Testing static variable behavior ===

[Main Program] Initial static_var value: 100
[Main Program] static_var address: 0x6104d8ba5010
[Main Program] After modification, static_var value: 200

--- Loading dynamic library ---

[Dynamic Lib] static_var value: 200          ← 看到了修改后的值！
[Dynamic Lib] static_var address: 0x6104d8ba5010  ← 相同的地址！

[Main Program] After lib call, static_var value: 200
```

**关键发现：** 主程序和动态库共享同一个 `static_var` 实例。

---

## 🔬 二进制层面深度分析

### 1. 符号表分析

#### Intel icx-cc + LTO

**主程序 `test_static_lto`：**
```
$ nm -C test_static_lto | grep static_var
0000000000404048 d static_var
00000000004012c0 T get_static_var_addr
00000000004012d0 T get_static_var_value
00000000004012e0 T set_static_var_value
```

**动态库 `libdynamic.so`：**
```
$ nm -C libdynamic.so | grep static_var
0000000000004010 d static_var
0000000000001140 T get_static_var_addr
0000000000001150 T get_static_var_value
0000000000001160 T set_static_var_value
```

**关键点：**
- 两个 `static_var` 都标记为 `d`（数据段）或 `l`（LOCAL）
- 地址完全不同：主程序 `0x404048`，动态库 `0x4010`（相对地址）
- 符号严格局部化，不导出

#### GCC + LTO

**主程序 `test_static_lto`：**
```
$ nm -C test_static_lto | grep static_var
0000000000004010 d static_var
0000000000001381 T get_static_var_addr
```

**动态库 `libdynamic.so`：**
```
$ nm -C libdynamic.so | grep static_var
0000000000004020 d static_var
000000000000119b T get_static_var_addr
```

虽然符号表显示不同地址，但运行时通过 PLT/GOT 机制解析到同一地址。

---

### 2. 反汇编代码分析

#### Intel icx-cc 主程序中的访问方式

```asm
00000000004012c0 <get_static_var_addr>:
  4012c0:  b8 48 40 40 00        mov    $0x404048,%eax  ← 直接硬编码地址
  4012c5:  c3                    ret
```

**特点：** 地址被 **直接内联为立即数**，无需任何间接寻址。

#### Intel icx-cc 动态库中的访问方式

```asm
0000000000001140 <get_static_var_addr>:
  1140:  48 8d 05 c9 2e 00 00  lea    0x2ec9(%rip),%rax  ← RIP相对寻址
  1147:  c3                    ret
```

计算：`0x1140 + 0x2ec9 + 7 = 0x4010`（动态库内部地址）

**特点：** 使用 **RIP 相对寻址**，访问自己 `.data` 段中的副本。

#### GCC 动态库中的访问方式

```asm
0000000000001090 <get_static_var_addr@plt>:
  1090:  f3 0f 1e fa           endbr64
  1094:  ff 25 76 2f 00 00     jmp    *0x2f76(%rip)  ← 通过PLT跳转

000000000000119b <get_static_var_addr>:
  119b:  f3 0f 1e fa           endbr64
  119f:  55                    push   %rbp
  11a0:  48 89 e5              mov    %rsp,%rbp
  11a3:  48 8d 05 76 2e 00 00  lea    0x2e76(%rip),%rax
  11aa:  5d                    pop    %rbp
  11ab:  c3                    ret
```

**特点：** 
- 先跳转到 **PLT (Procedure Linkage Table)** 桩代码
- PLT 通过 **GOT (Global Offset Table)** 解析符号
- 最终访问主程序导出的符号

---

### 3. 符号可见性详细分析

#### Intel icx-cc

```bash
$ readelf -s test_static_lto | grep static_var
    12: 0000000000404048     4 OBJECT  LOCAL  DEFAULT   24 static_var

$ readelf -s libdynamic.so | grep static_var
    10: 0000000000004010     4 OBJECT  LOCAL  DEFAULT   21 static_var
```

**关键：** 两个符号都是 `LOCAL`，且 Intel 编译器严格遵守局部性。

#### GCC

```bash
$ readelf -s test_static_lto | grep static_var
    12: 0000000000004010     4 OBJECT  LOCAL  DEFAULT   25 static_var

$ readelf -s libdynamic.so | grep static_var
    10: 0000000000004020     4 OBJECT  LOCAL  DEFAULT   24 static_var
```

虽然也是 `LOCAL`，但通过 `-Wl,-E` 链接选项，符号被导出到动态符号表。

---

### 4. 编译器优化策略对比

| 特性 | Intel icx-cc + LTO | GCC + LTO |
|------|-------------------|-----------|
| **static_var 地址** | 完全不同（隔离） | 运行时相同（共享） |
| **符号可见性** | 严格 LOCAL，不导出 | LOCAL 但可动态解析 |
| **主程序访问方式** | 直接硬编码地址 | 直接访问 |
| **动态库访问方式** | RIP 相对寻址（独立副本） | PLT/GOT 间接跳转 |
| **LTO 优化策略** | 激进内联，完全隔离 | 符号合并，共享实例 |
| **性能** | 更快（无间接跳转） | 稍慢（PLT 开销） |
| **C 语义正确性** | ✅ 严格符合标准 | ⚠️ 依赖链接器行为 |

---

## 🎯 核心原理解析

### Intel icx-cc LTO 的隔离机制

1. **激进的内联优化**
   - LTO 全局分析识别出 `static_var` 在不同编译单元中的定义
   - 决定为每个模块保留独立副本
   - 主程序中直接内联为立即数（`mov $0x404048,%eax`）
   - 动态库使用 RIP 相对寻址访问自己的副本

2. **符号局部化**
   - 严格遵守 `static` 关键字的语义
   - 不导出符号到动态符号表
   - 每个模块维护独立的变量实例

3. **避免动态链接开销**
   - 不生成 PLT/GOT 条目
   - 减少运行时符号解析
   - 提升性能

### GCC LTO 的共享机制

**重要澄清：GCC 并没有真正"导出" static 符号！**

实际机制是：
1. **`-Wl,-E` 导出访问函数，而非 static 变量本身**
   - `static_var` 始终是 LOCAL 符号，从未被导出
   - `-Wl,-E` 导出的是 `get_static_var_addr()` 等**非 static 函数**
   - 动态库通过调用主程序导出的函数，**间接访问**主程序的 static 变量

2. **间接访问机制**
   ```
   动态库 → 调用 get_static_var_addr() [undefined 符号]
         ↓
   动态链接器解析 → 主程序的 get_static_var_addr() [GLOBAL，因为 -Wl,-E]
         ↓
   返回主程序中 static_var 的地址
   ```

3. **验证：**
   ```bash
   # 有 -Wl,-E：访问函数被导出为 GLOBAL
   $ readelf -s test_static_lto | grep get_static_var
   17: 0000000000001392  16 FUNC  GLOBAL DEFAULT  16 get_static_var_value
   
   # 无 -Wl,-E：访问函数保持 LOCAL
   $ readelf -s test_no_export | grep get_static_var
   12: 0000000000001392  16 FUNC  LOCAL  DEFAULT  16 get_static_var_value
   
   # static_var 本身始终是 LOCAL，从未被导出！
   $ readelf -s test_static_lto | grep "static_var$"
   12: 0000000000004010   4 OBJECT  LOCAL  DEFAULT  25 static_var
   ```

4. **延迟绑定**
   - 使用 PLT/GOT 机制
   - 运行时动态链接器解析符号
   - 首次调用时绑定，后续调用直接跳转

---

## 💡 实际意义

### 为什么会有这种差异？

1. **`-Wl,-E` 的历史背景：Unix 插件架构**
   - 源自 1970s-1980s Unix 系统的插件/模块设计
   - 主程序需要向动态加载的插件提供 API 函数
   - `--export-dynamic` 允许主程序像共享库一样导出符号
   - **典型应用**：Apache/Nginx 模块、Python/Perl C 扩展、插件式应用

2. **GCC 的设计哲学**
   - **默认不导出符号**（性能和安全考虑）
   - **通过 `-Wl,-E` 支持插件架构**（灵活性）
   - 这是一个**特性**，不是 bug
   - 符合 Unix/Linux 传统

3. **Intel icx-cc 的不同权衡**
   - **性能优先**：激进的 LTO 内联优化
   - **严格符合 C 标准**：static 变量完全隔离
   - **牺牲插件灵活性**：即使有 `-Wl,-E` 也不导出访问函数
   - 更适合不需要插件架构的高性能场景

4. **C 语言标准的解释**
   - `static` 变量应该具有**内部链接**（internal linkage）
   - 理论上，不同编译单元的 `static` 变量应该是独立的
   - Intel icx-cc 的实现更符合标准语义
   - GCC 通过导出访问函数实现了"间接共享"

### 实际开发建议

1. **理解 `-Wl,-E` 的真正作用**
   - 它导出的是**函数**，不是 static 变量
   - 只在需要插件架构时使用
   - 不要误以为它会"导出 static 符号"

2. **不要依赖 static 变量的跨模块共享**
   - 不同编译器行为不一致
   - 应该使用 `extern` 显式声明需要共享的全局变量
   - 如果需要跨模块访问，设计明确的 API 函数

3. **插件架构的正确实践**
   - 主程序显式导出 API 函数（非 static）
   - 使用 `-Wl,-E` 或 `__attribute__((visibility("default")))`
   - 插件通过 `dlsym` 获取函数指针
   - 不要依赖"意外"的符号共享

4. **使用 LTO 时要注意**
   - LTO 可能改变符号的可见性和链接行为
   - Intel icx-cc 的 LTO 更激进，可能破坏依赖符号导出的代码
   - 充分测试不同编译器的行为

5. **性能敏感场景**
   - Intel icx-cc 的隔离机制性能更优
   - 避免 PLT/GOT 的间接跳转开销
   - 如果不需要插件架构，考虑不使用 `-Wl,-E`

---

## 🔧 技术细节

### 编译选项说明

- `-flto=auto`: 启用链接时优化，自动选择并行度
- `-fPIC`: 生成位置无关代码（Position Independent Code）
- `-Wl,-E`: 导出所有符号到动态符号表
- `-ldl`: 链接动态加载库（dlopen/dlsym）

### 工具使用

```bash
# 查看符号表
nm -C <binary>
objdump -t <binary>
readelf -s <binary>

# 查看反汇编
objdump -d <binary>

# 查看动态依赖
ldd <binary>
```

---

## 📚 参考资料

- [ELF Format Specification](https://refspecs.linuxfoundation.org/elf/elf.pdf)
- [Intel C++ Compiler Documentation](https://www.intel.com/content/www/us/en/docs/cpp-compiler/)
- [GCC Link Time Optimization](https://gcc.gnu.org/onlinedocs/gcc/Optimize-Options.html#index-flto)
- [Position Independent Code (PIC)](https://en.wikipedia.org/wiki/Position-independent_code)

---

## 📝 总结

这个项目清晰地展示了 **Intel icx-cc 和 GCC 在 LTO 模式下对 static 变量的不同处理策略**：

### 核心发现

1. **GCC 从未真正"导出" static 符号**
   - `static_var` 始终是 LOCAL 符号
   - `-Wl,-E` 导出的是访问函数（`get_static_var_addr` 等）
   - 动态库通过调用导出的函数**间接访问**主程序的 static 变量

2. **两种编译器的不同策略**
   - **Intel icx-cc**: 严格隔离，性能优先，符合 C 标准
   - **GCC**: 通过导出访问函数支持插件架构，兼容性优先

3. **`-Wl,-E` 的真正用途**
   - 为 Unix/Linux 插件架构设计
   - 允许动态加载的模块调用主程序的函数
   - 这是一个**特性**，不是 bug

### 关键教训

- 不要依赖 static 变量的跨模块共享
- 理解 `-Wl,-E` 导出的是函数，不是变量
- 不同编译器的 LTO 优化策略差异很大
- 编写可移植代码时要充分测试

理解这些差异对于编写可移植、高性能的 C 代码至关重要。

---

**作者**: 少远  
**日期**: 2026-01-04  
**环境**: Linux x86_64, Intel icx-cc, GCC

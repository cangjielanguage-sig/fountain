# 仓颉 `CFunc<T>` 的类型实参限制与实测记录

> 状态：**调研结论**（2026-12-30）。结论：`CFunc<T>` 的类型实参 `T` 必须是**源码中直接写出的函数类型字面量**，泛型形参（类型变量）与函数类型别名都不被接受；这一检查发生在泛型声明处，与调用点是否传入具体函数类型无关。
> 环境：WSL Ubuntu-24.04 x86_64，`cjc` 1.3.0-alpha.20261228001010（cjnative），`cangjie_compiler` 工作区源码。

## 1. 结论摘要

| 写法 | 是否编译 | 说明 |
| --- | --- | --- |
| `func inlineAsm<F>(arch: String, asm: String): CFunc<F>` | 否 | 声明处报 `cfunc type must be a function type` |
| 同上，加 `where F <: (CPointer<Unit>) -> Int64` | 否 | 同时报 `cfunc type` 与 `upper bound ... must be class or interface` |
| 调用点显式传具体函数类型 `inlineAsm<(CPointer<Unit>, CPointer<Int64>, Int64) -> Int64>(...)` | 否 | 错误仍落在声明处的 `F`，调用点不救 |
| `type JitEntry = (CPointer<Unit>, CPointer<Int64>, Int64) -> Int64` 后写 `CFunc<JitEntry>` | 否 | 别名不是 `FuncType` AST 节点，同样报 `cfunc type` |
| `func f(...): CFunc<(CPointer<Unit>, CPointer<Int64>, Int64) -> Int64>` | 是 | 函数类型字面量直接写在非泛型声明里（`JitExecutor` 即此写法） |
| 泛型函数返回 `CPointer<Unit>`，调用点写 `CFunc<(...) -> ...>(p)` | 是 | 仓颉 FFI 文档推荐的转换方式；类型字面量在调用点出现 |
| 宏生成 `inlineAsm<T>` 形式 | 不可行 | 本仓库/语言宏是 `macro Name(input: Tokens): Tokens`，无泛型形参，也没有 `@Name<T>` 语法 |

## 2. 编译器依据

`cangjie_compiler` 中 `CFunc` 的类型实参检查是**语法级**的（只认 `FuncType` AST 节点，不认解析后的类型等价关系）：

- `include/cangjie/Basic/DiagnosticSema.def:161`：`ERROR(sema_cfunc_type, "cfunc type must be a function type")`
- `src/Sema/PreCheck.cpp:473-487` `TypeCheckerImpl::GetTyFromASTCFuncType`：
  ```cpp
  auto typeArgs = type.GetTypeArgs();
  ...
  auto funcType = DynamicCast<FuncType>(typeArgs[0]);
  if (!funcType) {
      diag.Diagnose(typeArgs[0]->GetBegin(), typeArgs[0]->GetEnd(), DiagKind::sema_cfunc_type);
      return {TypeManager::GetInvalidTy()};
  }
  ```
  函数声明返回类型、参数类型里的 `CFunc<F>` 都走这里；`F` 的 AST 节点是泛型形参而非 `FuncType`，因此**声明阶段即报错**，与稍后调用点代入什么具体类型无关。
- `src/Sema/TypeCheckExpr/NameReferenceExpr.cpp:823-840` `InferCFuncExpr`（`CFunc<...>(ptr)` 构造表达式）：
  ```cpp
  // infer type arguments of CFunc is currently disallowed
  ...
  auto funcType = DynamicCast<FuncType>(&*nre.typeArguments[0]);
  if (!funcType) {
      diag.Diagnose(nre.typeArguments[0]->GetBegin(), nre.typeArguments[0]->GetEnd(),
                     DiagKind::sema_cfunc_type);
      ...
  }
  ```
  所以构造处也必须写出函数类型字面量；`CFunc<F>(p)`、`CFunc<JitEntry>(p)` 同样被拒。

## 3. 实测用例与报错原文

### 3.1 泛型声明（`CFunc<F>`）与 `CFunc` 构造

```cangjie
package probe

func make<F>(p: CPointer<Unit>): CFunc<F> {
    CFunc<F>(p)
}

func addr<F>(f: CFunc<F>): UIntNative {
    CPointer<Unit>(f).toUIntNative()
}

main(): Unit {
    let f = make<(Int64) -> Int64>(CPointer<Unit>())
    println(addr(f))
}
```

`cjc probe.cj` 输出（3 处错误）：

```text
error: cfunc type must be a function type      -- 第 3 行返回类型 CFunc<F>
error: cfunc type must be a function type      -- 第 7 行参数类型 CFunc<F>
error: cfunc type must be a function type      -- 第 4 行构造 CFunc<F>(p)
```

### 3.2 给泛型形参加函数类型上界

```cangjie
public func inlineAsm3<F>(asm: Array<Byte>): CFunc<F> where F <: (CPointer<Unit>) -> Int64 {
    CFunc<F>(CPointer<Unit>())
}
```

`cjc` 输出：

```text
error: cfunc type must be a function type
error: the upper bound '(CPointer<Unit>) -> Int64' of generic parameter 'Generics-F' must be class or interface
error: cfunc type must be a function type
```

函数类型不是 class/interface，不能作为泛型上界。

### 3.3 调用点传具体类型字面量 + 函数类型别名

```cangjie
package probe

type JitEntry = (CPointer<Unit>, CPointer<Int64>, Int64) -> Int64

func makeGeneric<F>(arch: String, asm: String): CFunc<F> {
    CFunc<F>(CPointer<Unit>())
}

func makeAlias(arch: String, asm: String): CFunc<JitEntry> {
    CFunc<JitEntry>(CPointer<Unit>())
}

func makeConcrete(arch: String, asm: String): CFunc<(CPointer<Unit>, CPointer<Int64>, Int64) -> Int64> {
    CFunc<(CPointer<Unit>, CPointer<Int64>, Int64) -> Int64>(CPointer<Unit>())
}

main(): Unit {
    // 调用点给出具体函数类型，声明处依然报错
    let a = makeGeneric<(CPointer<Unit>, CPointer<Int64>, Int64) -> Int64>("x86_64", "ret")
    let b = makeAlias("x86_64", "ret")
    let c = makeConcrete("x86_64", "ret")
    println(1)
}
```

`cjc` 输出（4 处错误，`makeConcrete` 无错）：

```text
error: cfunc type must be a function type   -- makeGeneric 返回类型 CFunc<F>
error: cfunc type must be a function type   -- makeAlias 返回类型 CFunc<JitEntry>
error: cfunc type must be a function type   -- CFunc<F>(...)
error: cfunc type must be a function type   -- CFunc<JitEntry>(...)
```

结论：**调用点写 `inlineAsm<(CPointer<Unit>, CPointer<Int64>, Int64) -> Int64>(...)` 也不能让泛型声明合法**；`CFunc<T>` 只接受直接书写的函数类型字面量，且所在声明必须是非泛型的（或该类型字面量不依赖泛型形参）。

### 3.4 能编译的写法（仓库现有用法）

```cangjie
func makeConcrete(...): CFunc<(CPointer<Unit>, CPointer<Int64>, Int64) -> Int64> {
    CFunc<(CPointer<Unit>, CPointer<Int64>, Int64) -> Int64>(p)
}
```

仓库实例：

- `f_jit/src/backend/JitExecutor.cj:170-171`：`let f = CFunc<(CPointer<Unit>, CPointer<Int64>, Int64) -> Int64>(CPointer<Unit>(unsafe { this.buf.rawPointer() + entryOff }))`
- `f_jit/src/runtime/HelperAddresses.cj:22/33`：`let f: CFunc<(Int64, CPointer<Unit>, CPointer<Int64>, Int64) -> Int64> = h_dispatch`
- `f_jit/src/test/diff/RealRunners.cj:127` 等测试

## 4. 为什么 `JitFunction` 可以带 `<T>` 而 `CFunc<T>` 不行

两者机制不同，`JitFunction` 并不是 `CFunc<T>` 的泛型包装：

- `JitFunction.call<T>(args: Array<Any>): T`（`f_jit/src/JitFunction.cj:148/160`）里的 `T` 是**值类型**参数：
  - `let want = JitFunction.localTypeOf<T>(rs)`（`:570`）把 `T` 映射到 `LocalType` 类型码，与函数的 `retType` 比较/解包；
  - `JitFunction` 的实际函数体是 `(JitContext, Array<Int64>) -> Int64` 闭包，不是 `CFunc`；
  - 真正调用机器码的 `CFunc` 是 `JitExecutor.cj:170-171` 的**固定具体签名** `CFunc<(CPointer<Unit>, CPointer<Int64>, Int64) -> Int64>`，与 `T` 无关；
  - 参数/返回值由 `CallMarshal`（`f_jit/src/CallMarshal.cj`）在运行期按类型码封送/解包。
- 换言之，若把 `JitFunction` 写成持有 `CFunc<T>` 字段的泛型类，同样会被 `sema_cfunc_type` 拒绝；它绕开的办法是「固定 ABI 的具体 `CFunc` + 运行期封送」，代价是每次调用多一层封送且只能处理可映射的类型。

## 5. 可行替代方案

1. **返回 `CPointer<Unit>`，调用点转换**（语言支持、零运行时开销、与 FFI 文档一致）：
   ```cangjie
   let p = inlineAsm("x86_64", asmText)
   let f = CFunc<(CPointer<Unit>, CPointer<Int64>, Int64) -> Int64>(p)
   ```
   `CFunc` 的类型实参在调用点以字面量出现，符合编译器检查。
2. **按签名提供非泛型重载**：例如 `public func inlineAsmJitEntry(arch: String, asm: String): CFunc<(CPointer<Unit>, CPointer<Int64>, Int64) -> Int64>`。函数体里直接写函数类型字面量即可编译；缺点是每种签名一个函数，不能泛型。
3. **运行期封送包装**（`JitFunction` 模式）：`T` 只作普通泛型参数，内部用固定签名 `CFunc` + 类型码封送；不是 `CFunc<T>`，性能低于直接 `CFunc` 调用。
4. **宏**：仓颉宏是 token 级的 `macro Name(input: Tokens): Tokens`（属性形式 `@Name[attr]` 的 attr 也是 tokens），没有泛型形参，也没有 `@Name<T>` 调用语法，无法生成 `inlineAsm<T>` 形式。

## 6. 复现方式

上述探针为独立单文件（`cjc probe.cj -o probe` 即可），源码片段已内嵌于 §3；编译器源码定位用 `cangjie_compiler` 仓库当前检出。若升级编译器后需复验，重跑 §3.1–§3.3 的三个片段并观察是否仍报 `sema_cfunc_type` 即可。

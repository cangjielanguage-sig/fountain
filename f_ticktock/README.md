# CRON定时器
`fountain::f_ticktock`是一个CRON定时器
---

## 创建定时器任务

```cj
import fountain::f_ticktock.*
import fountain::f_bean.*
import fountain::f_bean.macros.*

@Bean
public class TickTockTask <: CronTicktockTask {
    public prop cron: String {
        get() {
            '1/3-45 * * * * * *'//CRON表达式后面的*可以省略，即这个表达式可以改成1/3-45
        }
    }
    public func execute(): Unit {
        ...//定时任务逻辑
    }
    /**
     * 是否只执行一次的任务，需要只执行一次的重写这个方法
     *
     * @return true表示只执行一次，false表示执行多次。可以不实现这个函数，默认是false
     */
    public prop once: Bool {
        get() {
            return false
        }
    }
    /**
     * 是否可以并发执行任务
     *
     * @return true表示可以并发执行，false表示不可以并发执行。并发执行指的是上次任务的执行状态不会影响下次执行周期到达时是否执行。可以不实现这个函数，默认是false
     */
    public prop concurrentable: Bool {
        get() {
            return false
        }
    }
    /**
     * 当前任务是否正在执行。可以不实现，默认按「任务名+时间戳」记账判断；
     * 开发者可以覆盖这个方法实现自己的判断逻辑
     */
    public func executing(stamp: Int64): Bool
    /**
     * 重置执行状态。可以不实现，默认按「任务名+时间戳」记账重置；
     * 开发者可以覆盖这个方法实现自己的逻辑
     */
    public func reset(stamp: Int64): Unit
    /**
     * 任务名称。默认是定时任务实现类型的全限定名
     */
    public public open prop name: String {
        get() {
            ClassTypeInfo.of(this).qualifiedName
        }
    }
    public func toString(): String {
        return this.name
    }
}
```

### CRON表达式
每个时间单位都支持一样的语法，从左到右依次为：秒（SECONDLY）、分（MINUTELY）、时（HOURLY）、日（MONTH_DAILY）、月（MONTHLY）、周（WEEK_DAILY）、年（YEARLY）
- `*` 表示任意值
- `start-end` 表示在当前时间单位的时间范围，start是CRON表达式中当前时间单位的起始值，end表示结束值，取值范围是前闭后闭区间
- `start/step` start是CRON表达式中当前时间单位的起始值，end表示从起始值开始的时间间隔
- `start/step-end` start是CRON表达式中当前时间单位的起始值，step是从起始值开始的时间间隔，end表示结束值，取值范围是前闭后闭区间
- `,` 是CRON表达式中当前时间单位的多个值或多种表达方式的列表
  - `1,3,4,6,9`，表示任意一个值，当前时间在当前时间单位只要是其中一个值当前时间在当前时间单位就算满足条件
  - `1,3,5-10,12/3,15/2-45`，多种表达方式可以用`,`分隔，当前时间在当前时间单位只要满足任意一个表达式，当前时间在当前时间单位就算满足条件
- `L` 表示CRON表达式中当前时间单位的最后一个值，注意不是最大值。对于MONTH_DAILY，由于每个月份的天数不同，每个月的最后一天并不一样。
- 在同一个时间单位中可以用`,`分隔多种表达式
- `*/`、`*`、`*/*`、`*-*`、`*/*-*`、`*/1-*`、`*/1`、`min/*`、`min/*-*`、`min-*`、`min/1`、`min/1-*`、`*/*-max`、`*/1-max`、`*-max`、`min/*-max`、`min/1-max`、`min-max`
   - 这些表达方式都是一样的，意思是从当前时间单位的最小值到最大值的每一个值
- CRON表达式尾部的`*`可以省略

### 延迟任务
延迟任务是指任务注册到定时器延迟多长时间以后执行。
```cj
public abstract class DelayedTicktockTask <: CronTicktockTask {
    /**
     * 延迟任务的执行模式
     * DelayedPeriodic 是一个枚举，有两个取值：
     *   - FixedRate 固定执行频率，每次开始执行时间间隔一致，不论上次执行j 否执行完成，下次执行时间间隔一致
     *   - FixedDelay 固定执行间隔，两次相邻执行的时间间隔一致，绝不重叠执行，上次执行结束后间隔指定时间后再进行下次执行
     */
    public prop delayedPeriodic: DelayedPeriodic 
    /**
     * 任务注册到定时器是否立即执行
     */
    public prop immediate: Bool 
    /**
     * 延迟执行的时间间隔
     */
    public prop delay: Duration 
    /**
     * 定时任务逻辑
     */
    public func execute(): Unit 
}
```

### 注解式声明任务
`@TicktockTasks` 把一个类里的注解方法登记成定时任务，不必为每个任务单独写 `CronTicktockTask` 实现类：
```cj
import fountain::f_ticktock.*
import fountain::f_ticktock.macros.*
import fountain::f_bean.*        // 宏注入的 @Bean 展开后要用 BeanFactory

@TicktockTasks
public class ReportTasks {
    @CronTask[cron: '0 0 8 * * *']
    public func dailyReport(): Unit {
        ...//每天 8:00 执行
    }
    @DelayedTask[immediate: true, delay: '1s']
    public func warmUp(): Unit {
        ...//登记时立即执行一次，之后按延迟重复
    }
}
```
约定：
- 只有**public、非 static、无参**的方法会被登记；任务名是「类名#方法名」，同一个类（或不同类）里的多个方法互不覆盖。
- `@TicktockTasks` 会同时给类加上 `@Bean`；登记发生在类所在包的初始化阶段，生成的代码通过 `lookup<类名>()` 调用目标方法（bean 默认单例）。
- `@CronTask` / `@DelayedTask` 都继承公共基类 `TicktockTaskAnnotation`：宏展开时用 `TicktockTaskAnnotation.extract<类名>()` 收集类里所有无参方法上的注解，再交给 `TicktockTaskAnnotation.register(...)` 按注解类型登记成 `CronTicktockTaskImpl` 或 `DelayedTicktockTaskImpl`。
- 注解参数与同名任务接口的语义一致：`@CronTask` 的 `cron`/`once`/`concurrentable`、`@DelayedTask` 的 `delayedPeriodic`/`immediate`/`delay`。
- `delay` 是 **Duration 字符串**（注解参数必须是编译期常量，写不了 `Duration` 表达式）：单位 `d/h/m/s/ms/us/ns` 可连写，例如 `'1s'`、`'500ms'`、`'1m30s'`，解析规则与 `fountain::f_data` 的 `Duration.parse` 一致。
- 延迟任务以「当前时间 + delay」生成的 CRON 表达式登记，精度为秒。

### 织入切面的定时任务

需要给定时任务函数织入切面（`f_aspect`）时，用 `@WeavedTicktockTasks` 修饰类。它等价于同时使用 `@Pointcut` 与 `@TicktockTasks`：
```cj
import fountain::f_ticktock.*
import fountain::f_ticktock.macros.*
import fountain::f_bean.*

@WeavedTicktockTasks
public class WeavedReportTasks {
    @CronTask[cron: '0 0 8 * * *']
    public func dailyReport(): Unit {
        ...//每天 8:00 执行，执行时经过切面链
    }
}
```
- `@WeavedTicktockTasks` 展开为 `@Pointcut` + `@TicktockTasks`：类的公共实例成员函数都会被织入切面链（包括定时任务函数本身，因此任务触发时也会经过切面），同时按 `@TicktockTasks` 的约定给类注入 `@Bean` 并登记 `@CronTask` / `@DelayedTask` 任务。
- 织入规则由切面开发者定义（见 `f_aspect`）；没有切面命中时任务照常执行。
- 与 `@TicktockTasks` 一样只能修饰 class，任务方法仍要求 public、非 static、无参；`@WeavedTicktockTasks` 不支持属性写法。

## 公开API一览

| 类型 | 说明 |
|---|---|
| `TicktockTaskDef` / `TicktockTask` / `CronTicktockTask` / `DelayedTicktockTask` | 任务契约与三种任务基类 |
| `FuncCronTicktockTask` / `FuncInvocationTask` / `FuncInvocationCronTask` | 用函数/闭包表达的任务 |
| `DelayedPeriodic` | 延迟任务的执行模式（`FixedRate` 固定频率 / `FixedDelay` 固定间隔） |
| `@TicktockTasks` / `@WeavedTicktockTasks` / `@CronTask` / `@DelayedTask`（`fountain::f_ticktock.macros`） | 注解式声明定时任务：类上标 `@TicktockTasks`（同时注入 `@Bean`），方法上标 `@CronTask` 或 `@DelayedTask`；需要同时织入切面时类上改用 `@WeavedTicktockTasks`（= `@Pointcut` + `@TicktockTasks`） |
| `TicktockTaskAnnotation` | `@CronTask` / `@DelayedTask` 的公共基类（sealed abstract），提供收集与登记用的静态方法 |
| `CronTicktockTaskImpl` / `DelayedTicktockTaskImpl` | 注解方法生成的任务实现（由宏使用，也可直接构造） |
| `TicktockUnit` 及 `SecondlyTicktockUnit`、`MinutelyTicktockUnit`、`HourlyTicktockUnit`、`MonthDailyTicktockUnit`、`MonthlyTicktockUnit`、`WeekDailyTicktockUnit`、`YearlyTicktockUnit` | CRON 各时间单位的解析单元 |
| `CronCompiler` / `CronData` / `CronDataCollection` | CRON 表达式的编译与数据载体 |
| `Ticktock` | 定时器本体，驱动任务执行 |
| `TicktockInitializer` | 随应用启动注册到`f_app`的初始化器 |
| `TicktockException` | 模块异常 |

约定：`concurrentable`为`false`（默认）时，上次任务未结束就跳过本次；`once`为`true`的任务只执行一次；`executing`/`reset`默认按「任务名+时间戳」记账，可以覆盖。

## 实现说明（性能优化，对外行为不变）

定时器为已注册的 CRON 表达式维护一份时间索引：每个 tick 先按当前时间筛选候选任务，再对候选做精确匹配，命中才执行业务逻辑。筛选只负责排除「不可能在本 tick 触发」的任务，是否触发仍由 `CronDataCollection.matches` 判定，与不做索引时的语义完全一致。

- 索引按时间单位维护「值桶 / 未约束 / 动态 / 恒真」四类任务集合：`L` 按该单位的候选区间（日字段为 28~31，其余单位为固定值）展开进值桶，只在该区间内参与判定；只有年份约束进入每 tick 判定的动态集合；全通配任务单独成表、无条件候选。
- `addOrReplaceTask` / `removeTask` 与 tick 在同一把锁内更新索引，运行期动态增删安全。
- 表达式文本相同的任务在进程内共享同一份只读编译结果（缓存上限 4096 个表达式），降低注册开销与内存占用。

---

## 其他公开 API

以下声明未在上文展开，按「模块级 / 类型」分组列出（`extend` 里的成员归到被扩展的类型）；完整语义见 `src/` 下对应文件。

- `CronCompiler`：`static func compile(cronExpr: String): Collection<CronDataCollection>`
- `CronData`：`func convert(task: TicktockTask): TicktockTask`、`static func createLast(unit: TicktockUnit)`、`duration`（prop）、`func hashCode()`、`last`（prop）、`prop range: Range<Int64>`、`prop unit: TicktockUnit`
- `CronDataCollection`：`func hashCode()`、`func put(unit: TicktockUnit, data: CronData): Unit`、`func putLast(unit: TicktockUnit)`
- `FuncInvocationTask`：`func setConcurrentable(concurrentable: Bool)`、`func setFunction(function: () -> Unit)`、`setName`（func）、`func setOnce(once: Bool)`
- `HourlyTicktockUnit`：`current`（func）
- `MinutelyTicktockUnit`：`current`（func）
- `MonthDailyTicktockUnit`：`current`（func）、`func last(now: DateTime): Bool`
- `MonthlyTicktockUnit`：`current`（func）
- `SecondlyTicktockUnit`：`current`（func）
- `Ticktock`：`addOrReplaceDelayTask`（func）、`func emit(now: DateTime): Unit`、`static func getInstance(anyway!: Bool = true): ?Ticktock`、`instance`（prop）、`static func loadTasks(): Unit`、`shutdown`（func）
- `TicktockInitializer`：`prop dependencies: Array<String>`、`func initialize(): Unit`
- `TicktockTask`：`func hashCode(): Int64`
- `TicktockTaskAnnotation`：`static func extract<T>(): ArrayList<(TicktockTaskAnnotation, String)>`、`static func register(taskName: String, task: TicktockTaskAnnotation, callee: () -> Unit)`
- `WeekDailyTicktockUnit`：`current`（func）
- `YearlyTicktockUnit`：`func current(now: DateTime): Int64`

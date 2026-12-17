# CRON timer
`fountain::f_ticktock` is a CRON timer
---

## Creating a timer task

```cj
import fountain::f_ticktock.*
import fountain::f_bean.*
import fountain::f_bean.macros.*

@Bean
public class TickTockTask <: CronTicktockTask {
    public prop cron: String {
        get() {
            '1/3-45 * * * * * *'//The trailing * of a CRON expression may be omitted, i.e. this expression can be shortened to 1/3-45
        }
    }
    public func execute(): Unit {
        ...//Timer task logic
    }
    /**
     * Whether the task runs only once; override this method for tasks that must run only once
     *
     * @return true means run only once, false means run many times. This function may be left unimplemented; the default is false
     */
    public prop once: Bool {
        get() {
            return false
        }
    }
    /**
     * Whether the task may run concurrently
     *
     * @return true means concurrent execution is allowed, false means it is not. Concurrent execution means the state of the
     * previous run does not affect whether the task runs when the next period arrives. This function may be left unimplemented; the default is false
     */
    public prop concurrentable: Bool {
        get() {
            return false
        }
    }
    /**
     * Whether the current task is running. It may be left unimplemented; the default keeps accounts by
     * "task name + timestamp"; developers may override this method with their own check
     */
    public func executing(stamp: Int64): Bool
    /**
     * Reset the execution state. It may be left unimplemented; the default resets the account kept by
     * "task name + timestamp"; developers may override this method with their own logic
     */
    public func reset(stamp: Int64): Unit
    /**
     * Task name. By default it is the fully qualified name of the timer task implementation type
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

### CRON expression
Every time unit supports the same syntax; from left to right they are: second (SECONDLY), minute (MINUTELY), hour (HOURLY), day (MONTH_DAILY), month (MONTHLY), week (WEEK_DAILY), year (YEARLY)
- `*` means any value
- `start-end` means a range within the current time unit; start is the beginning value of the current time unit in the CRON expression and end is the ending value; the range is inclusive at both ends
- `start/step` start is the beginning value of the current time unit in the CRON expression, end denotes the interval starting from the beginning value
- `start/step-end` start is the beginning value of the current time unit in the CRON expression, step is the interval starting from the beginning value, and end is the ending value; the range is inclusive at both ends
- `,` is a list of several values or several forms of expression within the current time unit
  - `1,3,4,6,9` means any one value; the current time satisfies the condition in the current time unit as long as it equals one of them
  - `1,3,5-10,12/3,15/2-45`, several forms of expression may be separated by `,`; the current time satisfies the condition in the current time unit as long as it matches any one expression
- `L` means the last value of the current time unit in the CRON expression; note that this is the last value, not the maximum. For MONTH_DAILY, the last day of a month differs from month to month because months have different numbers of days.
- Several expressions may be separated by `,` within the same time unit
- `*/`, `*`, `*/*`, `*-*`, `*/*-*`, `*/1-*`, `*/1`, `min/*`, `min/*-*`, `min-*`, `min/1`, `min/1-*`, `*/*-max`, `*/1-max`, `*-max`, `min/*-max`, `min/1-max`, `min-max`
   - These forms are all the same, meaning every value from the minimum to the maximum of the current time unit
- The trailing `*` of a CRON expression may be omitted

### Delayed tasks
A delayed task is a task that runs after a delay once it is registered with the timer.
```cj
public abstract class DelayedTicktockTask <: CronTicktockTask {
    /**
     * Execution mode of a delayed task
     * DelayedPeriodic is an enum with two values:
     *   - FixedRate fixed execution rate: the interval between the start times of consecutive runs is constant, regardless of whether the previous run finished
     *   - FixedDelay fixed execution interval: the interval between two adjacent runs is constant and they never overlap; the next run starts a given time after the previous one ends
     */
    public prop delayedPeriodic: DelayedPeriodic 
    /**
     * Whether the task runs immediately when it is registered with the timer
     */
    public prop immediate: Bool 
    /**
     * Delay before execution
     */
    public prop delay: Duration 
    /**
     * Timer task logic
     */
    public func execute(): Unit 
}
```

### Declaring tasks with annotations
`@TicktockTasks` registers annotated methods of a class as timer tasks, so there is no need to write a separate `CronTicktockTask` implementation per task:
```cj
import fountain::f_ticktock.*
import fountain::f_ticktock.macros.*
import fountain::f_bean.*        // the injected @Bean expands to BeanFactory calls

@TicktockTasks
public class ReportTasks {
    @CronTask[cron: '0 0 8 * * *']
    public func dailyReport(): Unit {
        ...//runs every day at 08:00
    }
    @DelayedTask[immediate: true, delay: '1s']
    public func warmUp(): Unit {
        ...//runs once on registration, then repeats with the delay
    }
}
```
Conventions:
- Only **public, non-static, parameterless** methods are registered; the task name is "class name#method name", so several methods of the same class (or of different classes) never overwrite each other.
- `@TicktockTasks` also adds `@Bean` to the class; registration happens while the package of the class is initialised, and the generated code calls the target method through `lookup<the class>()` (beans are singletons by default).
- `@CronTask` / `@DelayedTask` both derive from the common base class `TicktockTaskAnnotation`: during macro expansion `TicktockTaskAnnotation.extract<the class>()` collects the annotations on every parameterless method of the class, then `TicktockTaskAnnotation.register(...)` registers each of them, by annotation type, as a `CronTicktockTaskImpl` or a `DelayedTicktockTaskImpl`.
- Annotation arguments mean the same as the properties of the corresponding task interface: `cron`/`once`/`concurrentable` for `@CronTask`, `delayedPeriodic`/`immediate`/`delay` for `@DelayedTask`.
- `delay` is a **Duration string** (annotation arguments must be compile-time constants, so a `Duration` expression cannot be used): units `d/h/m/s/ms/us/ns` may be concatenated, e.g. `'1s'`, `'500ms'`, `'1m30s'`; parsing follows `Duration.parse` of `fountain::f_data`.
- A delayed task is registered with a CRON expression derived from "now + delay"; its precision is one second.

### Timer tasks with aspect weaving

When aspects (from `f_aspect`) must be weaved into timer task functions, decorate the class with `@WeavedTicktockTasks`. It is equivalent to using `@Pointcut` and `@TicktockTasks` together:
```cj
import fountain::f_ticktock.*
import fountain::f_ticktock.macros.*
import fountain::f_bean.*

@WeavedTicktockTasks
public class WeavedReportTasks {
    @CronTask[cron: '0 0 8 * * *']
    public func dailyReport(): Unit {
        ...//runs every day at 08:00, through the aspect chain
    }
}
```
- `@WeavedTicktockTasks` expands to `@Pointcut` + `@TicktockTasks`: every public instance member function of the class is weaved into the aspect chain (including the timer task functions themselves, so a timer firing also passes through the aspects); at the same time, following the `@TicktockTasks` conventions, the class gets `@Bean` injected and its `@CronTask` / `@DelayedTask` methods are registered as timer tasks.
- The weaving rules are defined by the aspect developer (see `f_aspect`); tasks run normally when no aspect matches.
- Like `@TicktockTasks`, it may only decorate a class, and task methods must still be public, non-static and parameterless; `@WeavedTicktockTasks` takes no attributes.

## Public API overview

| Type | Description |
|---|---|
| `TicktockTaskDef` / `TicktockTask` / `CronTicktockTask` / `DelayedTicktockTask` | Task contracts and three task base classes |
| `FuncCronTicktockTask` / `FuncInvocationTask` / `FuncInvocationCronTask` | Tasks expressed with functions/closures |
| `DelayedPeriodic` | Execution mode of delayed tasks (`FixedRate` fixed rate / `FixedDelay` fixed delay) |
| `@TicktockTasks` / `@WeavedTicktockTasks` / `@CronTask` / `@DelayedTask` (`fountain::f_ticktock.macros`) | Declare tasks with annotations: `@TicktockTasks` on the class (which also injects `@Bean`), `@CronTask` or `@DelayedTask` on methods; when aspects must also be weaved in, use `@WeavedTicktockTasks` on the class instead (equivalent to `@Pointcut` + `@TicktockTasks`) |
| `TicktockTaskAnnotation` | Common base class of `@CronTask` / `@DelayedTask` (sealed abstract) providing the static methods used to collect and register tasks |
| `CronTicktockTaskImpl` / `DelayedTicktockTaskImpl` | Task implementations produced for annotated methods (used by the macro, may also be constructed directly) |
| `TicktockUnit` and `SecondlyTicktockUnit`, `MinutelyTicktockUnit`, `HourlyTicktockUnit`, `MonthDailyTicktockUnit`, `MonthlyTicktockUnit`, `WeekDailyTicktockUnit`, `YearlyTicktockUnit` | Parsing units for the CRON time units |
| `CronCompiler` / `CronData` / `CronDataCollection` | Compilation of CRON expressions and their data carriers |
| `Ticktock` | The timer itself, driving task execution |
| `TicktockInitializer` | Initializer registered with `f_app` at application startup |
| `TicktockException` | Module exception |

Conventions: when `concurrentable` is `false` (the default), the run is skipped if the previous one has not finished; a task with `once` set to `true` runs only once; `executing`/`reset` keep accounts by "task name + timestamp" by default and can be overridden.

## Implementation notes (performance optimisation, external behaviour unchanged)

The timer keeps a time index for the registered CRON expressions: on every tick it first selects candidate tasks according to the current time, then matches the candidates precisely, and runs the business logic only on a match. The selection only rules out tasks that cannot fire on this tick; whether a task fires is still decided by `CronDataCollection.matches`, so the semantics are exactly the same as without the index.

- The index keeps four sets of tasks per time unit (value buckets / unconstrained / dynamic / always-true): `L` is expanded into the value buckets of its candidate span (28~31 for the day field, a fixed value for the other units), so such tasks take part in the decision only inside that span; only a constrained year goes into the dynamic set that is decided on every tick; all-wildcard tasks are kept in a separate set and are always candidates.
- `addOrReplaceTask` / `removeTask` update the index under the same lock as a tick, so dynamic add/remove at runtime is safe.
- Tasks whose expression text is identical share one read-only compiled result within a process (cache limited to 4096 expressions), reducing registration cost and memory footprint.

---

## Other public API

The declarations below are not expanded above; they are grouped by module level and by type (members declared in `extend` blocks are listed under the extended type). See the corresponding files under `src/` for the full semantics.

- `CronCompiler`: `static func compile(cronExpr: String): Collection<CronDataCollection>`
- `CronData`: `func convert(task: TicktockTask): TicktockTask`, `static func createLast(unit: TicktockUnit)`, `duration` (prop), `func hashCode()`, `last` (prop), `prop range: Range<Int64>`, `prop unit: TicktockUnit`
- `CronDataCollection`: `func hashCode()`, `func put(unit: TicktockUnit, data: CronData): Unit`, `func putLast(unit: TicktockUnit)`
- `FuncInvocationTask`: `func setConcurrentable(concurrentable: Bool)`, `func setFunction(function: () -> Unit)`, `setName` (func), `func setOnce(once: Bool)`
- `HourlyTicktockUnit`: `current` (func)
- `MinutelyTicktockUnit`: `current` (func)
- `MonthDailyTicktockUnit`: `current` (func), `func last(now: DateTime): Bool`
- `MonthlyTicktockUnit`: `current` (func)
- `SecondlyTicktockUnit`: `current` (func)
- `Ticktock`: `addOrReplaceDelayTask` (func), `func emit(now: DateTime): Unit`, `static func getInstance(anyway!: Bool = true): ?Ticktock`, `instance` (prop), `static func loadTasks(): Unit`, `shutdown` (func)
- `TicktockInitializer`: `prop dependencies: Array<String>`, `func initialize(): Unit`
- `TicktockTask`: `func hashCode(): Int64`
- `TicktockTaskAnnotation`: `static func extract<T>(): ArrayList<(TicktockTaskAnnotation, String)>`, `static func register(taskName: String, task: TicktockTaskAnnotation, callee: () -> Unit)`
- `WeekDailyTicktockUnit`: `current` (func)
- `YearlyTicktockUnit`: `func current(now: DateTime): Int64`

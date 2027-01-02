# fountain::f_app API reference

> This document is compiled from the current source of the `f_app` module: the version follows `f_app/cjpm.toml` (currently `1.3.7`, kept in sync with `f_verdef/src/FountainVersion.cj`), and the output type is `dynamic`.
> Dependent packages: `f_base`, `f_concurrent`, `f_data`, `f_log`, `f_random`, `f_verdef`, plus `std.env` / `std.fs` / `std.process` / `std.regex` / `std.random` / `stdx.net.http` / `stdx.net.tls` (queried by `pub` for the artifact repository and for random strings).
> All types live in the single package `fountain::f_app` (there is no subpackage such as `f_app.SubCommand`).

## Contents

1. [Quick start](#1-quick-start)
2. [`App`: the application launcher](#2-app-the-application-launcher)
3. [Built-in subcommand reference](#3-built-in-subcommand-reference)
4. [Custom subcommands](#4-custom-subcommands)
5. [Application initialization](#5-application-initialization)
6. [`pub`: publishing modules in bulk](#6-pub-publishing-modules-in-bulk)
7. [Other public types](#7-other-public-types)
8. [Internal implementation](#8-internal-implementation)

---

## 1. Quick start

```cangjie
import fountain::f_app.*

main(args: Array<String>): Int64 {
    App(args, dynamic: true).boot()
}
```

That is exactly how the entry point of `fboot` itself (`fboot/src/main.cj`) is written.

## 2. `App`: the application launcher

```cangjie
public struct App {
    public App(
        private let args: Array<String>,                 // Command line arguments; args[0] is the subcommand name
        private let appHomeIsWorkingPath!: Bool = true,  // Not involved in any logic in the current source
        private let dynamic!: Bool = true,               // Whether to scan a directory and load the dynamic libraries in it (see section 4)
        private let name!: String = ''                   // Overrides the startup banner and the application name
    ) {}

    public func boot(): Int64                            // Dispatches on args[0]
    public static func start(args: Array<String>): Int64 // Equivalent to App(['run', ...args]).boot()
}
```

Dispatch rule: built-in subcommands are matched first (`run` / `shutdown` / `restart` / `module` / `workspace` / `cleanUpdate` / `build` / `test` / `count` / `version` / `help`); if none matches, the call goes to `SubCommandMediator.exec(args[0], args[1..])` (see section 4).

**Only `run` / `restart` / `test` and the "no command matched" path go through `load()`** (scan and load dynamic libraries →
`InitializerCollection.initialize()` → register the exit callback); `shutdown` / `version` / `help` / `count` / `build` and so on
neither scan nor initialize. `InitializerCollection.initialize()` is one-shot (it clears itself when it ends).

```cangjie
// Start the application with your own main function (the run subcommand is added automatically)
main(args: Array<String>): Int64 {
    App.start(args)
}
```

The arguments passed to `App.start(args)` look like `--dylibPattern='<dylib_name_regex_to_load>'` (that is, they are given from the point of view of the `run` subcommand).

Application name and banner:

* The application name is taken from the `name` argument; when it is not given, it is inferred from the load path (the result of `confirmTargetPath(args)`) —— if the path ends with `/target/release` the project directory name is used, if it ends with `/release` the name of the parent directory is used, otherwise the directory name of the path itself is used.
* At startup `run` prints `AppVersion.banner` + `'<application name>(<version>) started by <fountain version> in <elapsed time>'`; if a non-empty `banner.txt` exists in the project root, the `@ExtractAppVersion` protected macro of the `f_version` module uses it as the banner of `AppVersion` at compile time (see 3.6).

## 3. Built-in subcommand reference

| Subcommand | Form | Behavior |
| --- | --- | --- |
| `run` | `fboot run [PATH] --dylibPattern=<regex>` | Load the matching dynamic libraries under `PATH` (the current directory by default) → initialize all `Initializer`s → print the startup banner → `spawn` each `start()` in a new thread → **block forever** (`while(true){ sleep(Duration.Max) }`), so this command never returns |
| `shutdown` | `fboot shutdown <PID>` | `findProcess(pid).terminate()` and poll until the process exits; the `atExit` callbacks of the terminated process (the wrap-up logic registered by the modules) run as the process exits |
| `restart` | `fboot restart <PID> [PATH] --dylibPattern=<regex>` | `shutdown` first, then `run` |
| `module` | `fboot module [name]` | Run `cjpm init --type=dynamic` in the `name` directory (the current directory by default); if the target directory is the current directory or a direct subdirectory of it, the module name is added to the `members` of the `cjpm.toml` of the **parent directory** (that `cjpm.toml` must already exist); then `src/<module name>.cj` is written (content `package <module name>`) |
| `workspace` | `fboot workspace [dir]` | Run `cjpm init --workspace` in `dir` (the current directory by default) and rewrite its `cjpm.toml`: `[workspace] version = "1.0.0"` (a fixed value), each of the `f_base` / `f_verdef` dependencies takes its **latest published version in the Cangjie central repository** (queried from `getPackageMetadata`'s `data.version`; when the repository has no artifact for the module — `code 600009` — or the query still fails after 3 attempts, a warning is printed and the version falls back to fboot's own version), the empty `compile-option` is replaced with `--dy-std -Woff all --experimental --enable-local-mode --mock=off`, and the target and `path-option` configuration for each platform is filled in |
| `cleanUpdate` | `fboot cleanUpdate [PATH]` | Print the command, then run `cjpm clean --target-dir=<...>`, delete `cjpm.lock`, and run `cjpm update` |
| `build` | `fboot build [PATH] [args...]` | See 3.6 |
| `test` | `fboot test [PATH] [args...] --dylibPattern=<regex>` | Overlay `PATH/cjpm.toml` with `PATH/test/cjpm.toml`, `build` first and then start with `run`; when `--dylibPattern` is missing it throws `BootException("arg --dylibPattern='...' in command line is required")` |
| `unittest` | `fboot unittest` | Run `cjpm test` sequentially for every module under the working directory: if `.modules` exists, select modules from `[include]` (minus `[exclude]`); otherwise if `[include]` is absent, take all modules except `[exclude]`; if neither is specified or `.modules` is missing, run all modules. Modules run in ascending name order; after a module fails, the remaining modules still run, and the first non-zero exit code is returned |
| `count` | `fboot count [PATH] [--ext=cj] [--ignoreBrackets] [--ignoreComments] [--ignoreTests] [--ignoreDemos]` | Count per module: a module root is a directory whose `cjpm.toml` contains `[package]` (workspace manifests are not modules; nested modules are counted separately and not included in their parent); each module reports packages (the module's `src` and its subdirectories), files and lines (by `--ext=cj` by default; pure bracket lines, comments, tests/demos can be ignored), printed in ascending order of lines (ties by module name ascending), followed by the totals of packages/files/lines, module count and elapsed time; directories whose path contains `/.worktrees/` or `/.autocode/` are skipped; when the given path contains no module, the path itself is counted as a single module |
| `version` | `fboot version [x.y.z] [msg] [tag [tagmsg]]` | See 3.7 (used to manage fountain itself) |
| `help` | `fboot help` | Print the help text (the descriptions of the built-in commands are hard-coded in `HelpCommand.cj` and differ slightly from this section: it does not contain `test`, the `module` entry says "the current directory" while it actually modifies the parent directory, and `unittest` is included) |
| `pub` | `fboot pub <x.y.z> [--skip-lint] [--skip-test]` | A subcommand registered by `PublishCommand`, see section 6 |
| `randhex` | `fboot randhex <n>` | Registered by `RandHexCommand`: prints an `n`-digit random lower-case hexadecimal string (`RandomString().randomLowerHex(n)`) |

### 3.6 Details of `build`

* `[PATH]` must be the first argument after `build` and may only be the path itself; the current directory is the default.
* The remaining arguments fall into two kinds: the `--key=value` form is turned into an **environment variable** passed to the `cjpm build` child process (merged with the current process environment), and the other arguments are passed as command line arguments of `cjpm build` unchanged.
* The build stage no longer generates a temporary version module, rewrites `cjpm.toml`, runs `cjpm init`, or registers temporary directory cleanup: the `fountain::f_version` module that the application depends on reads `name`/`version` from the project root `cjpm.toml` and `banner.txt` at compile time via the `@ExtractAppVersion` protected macro, expanding to an `AppVersion.set(...)` initialization call (see the `f_version` module README).
* What is finally executed is `cjpm build --target-dir=<targetDir> <other arguments>` (`targetDir` is derived from `PATH` and the working directory).

### 3.7 Details of `version`

Only used to manage fountain itself (requires password-less git access):

* `fboot version`: prints `FountainVersion` (the `f_verdef` module).
* `fboot version x.y.z [msg] [tag [tagmsg]]`: `git pull` → recursively rewrite the `version` of every `cjpm.toml` under the working directory to `x.y.z`, and update `cjc-version` to the version reported by `cjc -v` → if the working directory belongs to the `fountain` / `fboot` project, replace the `fountain(x.y.z)` and `release-x.y.z` in `f_verdef/src/FountainVersion.cj` → `git add .` → `git commit` (when `msg` is absent the message is `Some codes were changed, version: x.y.z`) → as soon as a `tag` argument is present, run `git tag -a release-x.y.z -m <commit message>` (an extra `tagmsg` is only concatenated as an additional line; the `tagmsg` given by the user is not actually used directly) → `git push` and `git push origin release-x.y.z`.
* The version number must be three dot-separated numeric segments (regex `^\d+\.\d+\.\d+$`); otherwise only a message is printed and nothing is executed.

## 4. Custom subcommands

```cangjie
package fountain::f_app

public interface SubCommand {
    /**
     * Subcommand name, i.e. fboot <subcommand>
     */
    prop command: String
    /**
     * Execution; args are the command line arguments after the subcommand name has been removed
     */
    func exec(args: Array<String>): Int64
}

public struct SubCommandMediator {
    /**
     * Register a subcommand (recommended in the static init() of the implementing type)
     */
    public static func register(command: SubCommand): Unit
    public static func exec(command: String, args: Array<String>): Int64
}
```

The execution path of `SubCommandMediator.exec`:

1. A registered command is hit → execute it directly;
2. No hit → call `load(args, true)`: scan the directory and load the matching dynamic libraries (the matching rule is in section 8); the `static init` of the libraries completes `SubCommandMediator.register`, and then it **retries** once;
3. Still no hit → throw `BootException`, whose message lists the built-in commands and the registered command names.

### Reference implementation

Compile the subcommand into a dynamic library, put the library in some directory, and then run the following in that directory:

```
fboot <subcommand name> [PATH] --dylibPattern='<dylib_name_regex_to_load>'
```

```cangjie
package org::module.pkg

import fountain::f_app.{SubCommand, SubCommandMediator}

public struct NewSubCommand <: SubCommand {
    static init() {
        SubCommandMediator.register(NewSubCommand())
    }
    public prop command: String {
        get() {
            'newcmd'
        }
    }
    public func exec(args: Array<String>): Int64 {
        // do something
        0
    }
}
```

When `dynamic` is `false` (`App(..., dynamic: false)`) no dynamic library scan takes place, and only the built-in commands and the subcommands statically linked into the process are available.

## 5. Application initialization

```cangjie
/**
 * Application initialization API. Application code usually does not need to implement this interface.
 */
public interface Initializer {
    /**
     * Name of the functionality to initialize
     * Some functionality can only be initialized by explicitly calling a function; fountain::f_bean, fountain::f_mvc,
     * fountain::f_orm and fountain::f_ticktock are all of this kind
     */
    prop name: String
    /**
     * Dependencies; the current functionality may only be initialized after these have been initialized
     */
    prop dependencies: Array<String> {
        get() {
            []
        }
    }
    /**
     * Call this function to complete the initialization
     */
    func initialize(): Unit
    /**
     * Return the start function. Whether calling the returned function blocks depends on the implementation; for
     * example, calling the start function of mvc starts the http service and blocks forever.
     * Therefore the start functions of different modules or functionalities must not depend on one another, otherwise
     * initialization could not complete successfully if two start implementations block.
     */
    func start(): Unit {}
}
```

```cangjie
public struct InitializerCollection {
    /**
     * Register the initialization function of a module. An application APP usually does not need to call it.
     */
    public static func register(initializer: Initializer): Unit
    /**
     * Run initialize() on every Initializer and return providers; provider() returns the instance.
     * Called by App during the loading stage; a host that needs custom extensions may also call it
     * directly and pattern-match the instances.
     */
    public static func initialize(): ArrayList<() -> Initializer>
}
```

Behavior:

* `register` is thread safe (an internal `Mutex`); registration records the "is depended on" relations of `dependencies`.
* Initialization order: as long as **some module in the `dependencies` of an `Initializer` has not finished initializing**, it is put back into the queue to wait, so the dependency chain is topologically sorted automatically; when `initialize()` completes, it returns a provider for each instance.
* `App.run()` calls `provider()` for each provider to obtain the instance, then `spawn`s its `start()`; the main thread then blocks forever. Whether `start()` blocks is up to each module.
* A host that needs custom extensions (for example fdbm) may call `initialize()` itself, iterate the returned `ArrayList<() -> Initializer>`, and pattern-match the required interface implementations; fdbm does not call `start()`.
* The customary approach of other modules: define `<module name>Initializer <: Initializer` and call `InitializerCollection.register(...)` in `static init()` (for example the `BeanInitializer` of `f_bean`, the `MVCInitializer` of `f_mvc`, the `ORMInitializer` of `f_orm`). When the dynamic libraries are loaded during the `run` stage, these `static init()` functions run automatically to complete registration, and application code usually does not need to call them by hand.
* The `AppVersion` of the `f_verdef` module (written by `AppVersion.set` when the `@ExtractAppVersion` protected macro of the `f_version` module initializes its package) provides the startup banner and the application version, part of the same "effective as soon as it is loaded" mechanism.

## 6. `pub`: publishing modules in bulk

```
fboot pub <x.y.z> [--skip-test] [--skip-lint]
```

* Implemented by `PublishCommand` (a `SubCommand` of `f_app` itself; since `fboot` depends on `f_app`, executing it requires no extra dynamic library).
* The first positional argument must be a version number of the form `x.y.z`, otherwise an exception is thrown; if the arguments immediately after it start with `--` (such as `--skip-test`, `--skip-lint`), they are passed to `cjpm bundle` unchanged (that is, `cjpm bundle --skip-test --skip-lint` is executed), otherwise only `cjpm bundle` is run.
* When publishing several modules in a row, a `.modules` file can be placed in the project root to select the scope:

```
[include]
# One module name per line,
# If the current directory is also a module to publish, use . to refer to it
# Lines starting with # are comments

[exclude]
# These are ignored modules; they are removed from include

[detention]
# The modules here are not published but temporarily retained; unfinished module names can be put here so that,
# once they are finished later, you will not forget to add them to include or exclude
```

* When `[include]` and `[exclude]` are both present, exclude wins (removed from include); you may also omit both (publish every module that is traversed). Empty lines and lines starting with `#` are ignored; a missing `.modules` file is equivalent to omitting both. The parsing and module selection logic of `.modules` is shared by `PublishCommand` and `UnitTestCommand` (`f_app/src/ModuleSelection.cj`).
* Validation: the modules in `[include]` must exist in the module tree of the working directory; if a module to publish depends on a module of the same project that is **not part of the publishing scope**, an exception is thrown with a hint; a module depending on itself also throws.
* Publishing order: automatically sorted by the dependencies between modules —— as long as there is a depended-on module "in the same project and not yet published completely", the current module is put back into the queue to wait.
* Incremental publish planning (`planPublish`): the candidate set (the `includes` selected by `.modules`) is enqueued and judged one by one (a module already judged is recorded, and ignored if it shows up in the queue again):
  * First query the latest published version of the module in the artifact repository (`getPackageMetadata?group=<org>&moduleName=<module>`, without `version`; `600009` means the module does not exist there yet):
    * The repository does not have the module → bundle and publish it;
    * The repository already has it → use the module's **latest published version in the repository as the baseline** (NOT the previous global release tag; a skipped unchanged module may still be at an older version there), resolve the corresponding `release-<version>` (or `.alpha` / `.beta`) tag and use `git diff` to tell whether there is a substantial change from that version to the current workspace (changing only `version` / `cjc-version` in `cjpm.toml` or the `Version` constant in `FountainVersion.cj` does not count): unchanged → skip, changed → bundle and publish;
  * Cascading publish: when a module is published, the modules depending on it must be republished with the same publishing version (force-published even if unchanged, cascading on to their dependents; e.g. c depends on b and b depends on a: when b changes, c is also published at the current version while unchanged a is skipped);
  * Dependency version rewriting: when a module is published, each same-project dependency in its `cjpm.toml` is pinned to that dependency's **latest published version** — the current publishing version if the dependency is published in this run, otherwise the dependency's latest published version in the artifact repository (an unchanged dependency gets no new version, so it must not be written as the current publishing version);
  * When the tag cannot be resolved, git is unavailable, or the directory is not a git repository, it conservatively treats the module as "changed" and publishes everything as before;
  * A skipped module executes no `cjpm` command at all and is removed from the pending queue directly (so its dependents no longer wait for it).
* Steps for each module:
  1. `checkPublished(..., once: true)` first probes whether that version already exists in the artifact repository and skips the actual publishing if it does (`https://pkg.cangjie-lang.cn/v1/artifact/getPackageMetadata?...`);
     note that a failed probe (response parsing error, empty body) is **swallowed and treated as "not published"**, retrying forever with backoff; `once=true` also does not make it return false because of a failure;
  2. Rewrite the `version` of its `cjpm.toml` to the publishing version and rewrite each same-project `path` / `git` dependency to that dependency's latest published version (the publishing version for dependencies published in this run, and their latest version in the artifact repository for skipped ones),
     and only then back up the current content as `cjpm.toml.bak` (the backup is restored in `finally` when publishing ends ⇒ **the restored `version` is still the publishing version**);
  3. `cjpm clean` → delete `cjpm.lock` → `cjpm bundle ...` → `cjpm publish`;
  4. If the module is depended on by other modules, poll the repository with Fibonacci backoff until that version can be installed,
     after which `checkPublished` itself runs `cjpm install <organization>::<module>-<version>`;
  5. The success or failure of each step is judged by capturing fixed lines on the stdout of the child process (such as `cjpm clean success`), **not by the exit code**; a failure in any step prints the stack and retries the whole flow.
* The stdout and stderr of the child process are read **concurrently**, each by its own `spawn` task (so neither pipe can block the other when it fills up); success lines are looked for on stdout only. When stderr prints `Error: ... '<path>/cjpm.toml' does not exist` (the module source in the artifact repository cache is missing its `cjpm.toml`), the path between the first single quote of that line and `cjpm.toml` (that is, the module directory missing the file) is removed recursively and, once the removal succeeds, the same `cjpm` command is re-run — no longer composing `<repository cache>/repository/source/<module>` from the module name, nor reading `[repository.cache].path` from `~/.cjpm/cangjie-repo.toml`.
* At the end it prints `publish completed in <elapsed time>`.

## 7. Other public types

| Type | Description |
| --- | --- |
| `BootException <: Exception` | `init(message: String)`; used for unknown subcommands, a missing `--dylibPattern` in `test`, and similar cases |
| `ModuleInfo` | Module metadata for `pub`: `public var dependenced: Int64` (number of dependents), `public var organization: String = 'default'`, `public let dependencing = ArrayList<String>()` (list of depended-on modules) |
| `PublishCommand <: SubCommand` | The `pub` subcommand implementation, `command = 'pub'`, registered by `static init()` |
| `UnitTestCommand <: SubCommand` | The `unittest` subcommand implementation, `command = 'unittest'`, registered by `static init()`; selects modules via `.modules` and runs `cjpm test` one by one |
| `RandHexCommand <: SubCommand` | The `randhex` subcommand implementation, `command = 'randhex'`, registered by `static init()` |

## 8. Internal implementation

The following symbols are package-visible (internal) and are listed here to make troubleshooting easier:

| Symbol | Description |
| --- | --- |
| `internal func load(args: Array<String>, dynamic: Bool): (Path, ArrayList<() -> Initializer>)` | Determine the target path (`confirmTargetPath`) → choose the extension by platform (Windows `.dll` / macOS `.dylib` / others `.so`; the library search path variable is not actually set) → when `dynamic` is true, recursively scan and `PackageInfo.load` the libraries whose file names match `^lib.*(<value of --dylibPattern>).*$` → call `InitializerCollection.initialize()` → register `ExitCallbacks.toExitGracefully()`. Note that the extraction of `--dylibPattern` (`extractPattern`) is "take the next index after the first non-`--dylibPattern=` argument" and then slice ⇒ only the form "the regex immediately follows the first positional argument" works; omitting `PATH` or giving no positional argument causes an out-of-bounds index |
| `internal func confirmTargetPath(args: Array<String>): Path` | The passed `args` no longer include the subcommand name; when `args[0]` does not start with `-` it is taken as the path (created if it does not exist), otherwise the current working directory is used; returns the normalized absolute path |
| `internal let log` | `LoggerFactory.getLogger<App>()` |
| `internal func parseModulesSelection / resolveModulesSelection / allModules` | `.modules` parsing (include/exclude/detention, `.` mapping, missing file yields an empty selection), include validation and module selection, and top-level module discovery under the working directory (directories containing `cjpm.toml`; hidden directories skipped); shared by `PublishCommand` and `UnitTestCommand` |
| `internal func planPublish / findReleaseTag / isVersionOnlyLine / isVersionOnlyDiff / modulesOfChangedFiles / resolveDependencyVersions / dependencyTargetVersion / gitOutput / gitTags / gitChangedModules` (`f_app/src/PublishPlan.cj`) | Incremental publish planning: candidate-queue decisions (publish only when missing from the repository or changed; dependents are force-published cascading at the same version), release tag resolution by version, version-only diff detection, mapping from git changed files to module names, dependency version resolution (published module → current publishing version, skipped module → its latest published version in the artifact repository), and git subprocess queries |

> Behavior not covered by this document follows `f_app/src/**/*.cj` (the previous topic-based excerpts under `f_app/doc/*.md` have been deleted; this README is the only source).

---

## Other public API

The declarations below are not expanded above; they are grouped by module level and by type (members declared in `extend` blocks are listed under the extended type). See the corresponding files under `src/` for the full semantics.

- Module level: `BuildCommand` (class), `CleanUpdateCommand` (class), `CountCommand` (class), `HelpCommand` (class), `ModuleCommand` (class), `RestartCommand` (class), `RunCommand` (class), `ShutdownCommand` (class), `TestCommand` (class), `VersionCommand` (class), `WorkspaceCommand` (class)

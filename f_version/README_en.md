# f_version

## STDX dependency

Configure the environment variable: `export CANGJIE_STDX_DYNAMIC_PATH=/path/to/dynamic_stdx`

This module provides the framework with the version number of the application project, the version number of the fountain utility library, and the process startup time.

## fountain version number

```cj
//When building fountain with fboot, the version number is replaced with the latest one
public const Version = "1.3.7"
public const FountainVersion: String = "fountain(" + Version + ")"
```

`Version` is a constant written by `fboot version x.y.z` or by the `cangjie.sh` script at release time; do not change it by hand.

## Application project version number

`f_version` uses the `@ExtractAppVersion` protected macro to read the current project root's `cjpm.toml` and `banner.txt` at compile time, and expands them into a top-level `AppVersion.set(banner, name, version)` call. Project files are not read at runtime, and `fboot build` no longer creates a temporary version module.

- `version` / `name` are parsed from the project root `cjpm.toml` (both `[package]` and `[workspace]` are supported): `name` falls back to the project directory name when missing or empty, and `version` stays an empty string when missing or empty;
- when `banner.txt` exists, is readable and is non-empty after trimming whitespace, its original content is used; otherwise the built-in default ASCII banner is used; a missing or unreadable `banner.txt` also falls back to the default banner;
- a missing or unreadable `cjpm.toml` does not throw: it is treated as `version` empty and `name` equal to the directory name.

```cj
public struct AppVersion {
    /**Called by the code expanded from the @ExtractAppVersion protected macro; should be called only once per process*/
    public static func set(banner: String, name: String, version: String): Unit
    /**The startup BANNER of the application; an empty string when set has not been called*/
    public static prop banner: String
    /**Application name; an empty string when set has not been called*/
    public static prop name: String
    /**Application version number; an empty string when set has not been called*/
    public static prop version: String
}
```

When `set` has not been called, the three properties of `AppVersion` return empty strings (they do not throw), so the caller must check for emptiness itself. The `%app` and `%appver` placeholders of `f_log` take their values from these three properties.

## Process startup time

```cj
/**Evaluated when the f_version package is initialized; serves as the starting point for application startup timing*/
public let AppStarts: MonoTime
```

`AppStarts` is a top-level `let`, evaluated when the `f_version` package is initialized; `f_app` uses it to compute the application startup time.

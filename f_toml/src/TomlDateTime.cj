/*
Copyright (c) 2026 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/
package fountain::f_toml

public struct TomlDate <: Equatable<TomlDate> & ToString {
    public let year: Int64
    public let month: Int64
    public let day: Int64

    public init(year: Int64, month: Int64, day: Int64) {
        this.year = year
        this.month = month
        this.day = day
    }

    public operator func ==(that: TomlDate): Bool {
        this.year == that.year && this.month == that.month && this.day == that.day
    }

    public func toString(): String {
        "${pad(this.year, 4)}-${pad(this.month, 2)}-${pad(this.day, 2)}"
    }
}

public struct TomlTime <: Equatable<TomlTime> & ToString {
    public let hour: Int64
    public let minute: Int64
    public let second: Int64
    public let fraction: String

    public init(hour: Int64, minute: Int64, second: Int64, fraction!: String = "") {
        this.hour = hour
        this.minute = minute
        this.second = second
        this.fraction = fraction
    }

    public operator func ==(that: TomlTime): Bool {
        this.hour == that.hour && this.minute == that.minute && this.second == that.second &&
            this.fraction == that.fraction
    }

    public func toString(): String {
        let body = "${pad(this.hour, 2)}:${pad(this.minute, 2)}:${pad(this.second, 2)}"
        if (this.fraction.size == 0) {
            body
        } else {
            "${body}.${this.fraction}"
        }
    }
}

public struct TomlOffsetDateTime <: Equatable<TomlOffsetDateTime> & ToString {
    public let date: TomlDate
    public let time: TomlTime
    public let offsetMinutes: Int64

    public init(date: TomlDate, time: TomlTime, offsetMinutes: Int64) {
        this.date = date
        this.time = time
        this.offsetMinutes = offsetMinutes
    }

    public operator func ==(that: TomlOffsetDateTime): Bool {
        this.date == that.date && this.time == that.time && this.offsetMinutes == that.offsetMinutes
    }

    public func toString(): String {
        "${this.date.toString()}T${this.time.toString()}${formatOffset(this.offsetMinutes)}"
    }
}

public struct TomlLocalDateTime <: Equatable<TomlLocalDateTime> & ToString {
    public let date: TomlDate
    public let time: TomlTime

    public init(date: TomlDate, time: TomlTime) {
        this.date = date
        this.time = time
    }

    public operator func ==(that: TomlLocalDateTime): Bool {
        this.date == that.date && this.time == that.time
    }

    public func toString(): String {
        "${this.date.toString()}T${this.time.toString()}"
    }
}

public struct TomlLocalDate <: Equatable<TomlLocalDate> & ToString {
    public let date: TomlDate

    public init(date: TomlDate) {
        this.date = date
    }

    public operator func ==(that: TomlLocalDate): Bool {
        this.date == that.date
    }

    public func toString(): String {
        this.date.toString()
    }
}

public struct TomlLocalTime <: Equatable<TomlLocalTime> & ToString {
    public let time: TomlTime

    public init(time: TomlTime) {
        this.time = time
    }

    public operator func ==(that: TomlLocalTime): Bool {
        this.time == that.time
    }

    public func toString(): String {
        this.time.toString()
    }
}

internal func pad(value: Int64, width: Int64): String {
    var text = value.toString()
    while (text.size < width) {
        text = "0" + text
    }
    text
}

internal func formatOffset(offsetMinutes: Int64): String {
    if (offsetMinutes == 0) {
        return "Z"
    }
    let negative = offsetMinutes < 0
    let absolute = if (negative) {
        -offsetMinutes
    } else {
        offsetMinutes
    }
    let sign = if (negative) {
        "-"
    } else {
        "+"
    }
    "${sign}${pad(absolute / 60, 2)}:${pad(absolute % 60, 2)}"
}

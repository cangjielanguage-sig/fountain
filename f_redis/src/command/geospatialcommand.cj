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
package fountain::f_redis.command

import std.collection.{ArrayList, HashMap, HashSet}
import fountain::f_data.json.JsonValue
import fountain::f_redis.exception.UnavailableNodeException
import fountain::f_redis.value.*


public interface GeospatialCommand {
    func geoadd(key: String, longitude: Float64, latitude: Float64, member: String, nx!: Bool, xx!: Bool, change!: Bool): Int64
    func geodist(key: String, member1: String, member2: String, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool): ?Float64
    func geohash(key: String, members!: Array<String>): ArrayList<?String>
    func geopos(key: String, members!: Array<String>): ArrayList<?(Float64, Float64)>
    func georadius(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, count!: ?Int64, any!: Bool, asc!: Bool, desc!: Bool): ArrayList<String>
    func georadiusbymember(key: String, member: String, radius: Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, count!: ?Int64, any!: Bool, asc!: Bool, desc!: Bool): ArrayList<String>
    func georadiusbymemberRo(key: String, member: String, radius: Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, count!: ?Int64, any!: Bool, asc!: Bool, desc!: Bool): ArrayList<String>
    func georadiusRo(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, count!: ?Int64, any!: Bool, asc!: Bool, desc!: Bool): ArrayList<String>
    func geosearch(key: String, frommemberMember!: ?String, fromlonlatLongitude!: ?Float64, fromlonlatLatitude!: ?Float64, byradiusRadius!: ?Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, byboxWidth!: ?Float64, height!: ?Float64, m2!: Bool, km2!: Bool, ft2!: Bool, mi2!: Bool, asc!: Bool, desc!: Bool, count!: ?Int64, any!: Bool): ArrayList<String>
    func geosearchstore(destination: String, source: String, frommemberMember!: ?String, fromlonlatLongitude!: ?Float64, fromlonlatLatitude!: ?Float64, byradiusRadius!: ?Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, byboxWidth!: ?Float64, height!: ?Float64, m2!: Bool, km2!: Bool, ft2!: Bool, mi2!: Bool, asc!: Bool, desc!: Bool, count!: ?Int64, any!: Bool, storedist!: Bool): Int64
    func georadiusWithDetail(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, count!: ?Int64, any!: Bool, asc!: Bool, desc!: Bool): ArrayList<GeoResult>
    func geosearchWithDetail(key: String, frommemberMember!: ?String, fromlonlatLongitude!: ?Float64, fromlonlatLatitude!: ?Float64, byradiusRadius!: ?Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, byboxWidth!: ?Float64, height!: ?Float64, m2!: Bool, km2!: Bool, ft2!: Bool, mi2!: Bool, asc!: Bool, desc!: Bool, count!: ?Int64, any!: Bool): ArrayList<GeoResult>
}

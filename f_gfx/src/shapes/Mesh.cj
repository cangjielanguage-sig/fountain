/*
Copyright (c) 2027 WuJingrun（吴京润）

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
package fountain::f_gfx.shapes

import std.collection.{ArrayList, HashMap}
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*

public struct Vertex <: ToString {
    public let position: Point3
    public let normal: Vec3
    public let u: Float64
    public let v: Float64

    public init(position: Point3, normal: Vec3, u!: Float64 = 0.0, v!: Float64 = 0.0) {
        this.position = position
        this.normal = normal
        this.u = u
        this.v = v
    }

    public func toString(): String {
        "Vertex(${this.position})"
    }
}

public class Geometry {
    public let vertices: Array<Vertex>
    public let indices: Array<Int64>

    public init(vertices: Array<Vertex>, indices: Array<Int64>) {
        for (idx in indices) {
            if (idx < 0 || idx >= vertices.size) {
                throw GfxException(GfxErrorKind.InvalidArgument, "索引越界：${idx}")
            }
        }
        this.vertices = vertices
        this.indices = indices
    }

    public func triangleCount(): Int64 {
        this.indices.size / 3
    }
}

public struct Material <: ToString {
    public let color: Color
    public let wireframe: Bool
    public let doubleSided: Bool
    public let lighting: Bool

    public init(
        color!: Color = Color(0.8, 0.8, 0.8),
        wireframe!: Bool = false,
        doubleSided!: Bool = true,
        lighting!: Bool = true
    ) {
        this.color = color
        this.wireframe = wireframe
        this.doubleSided = doubleSided
        this.lighting = lighting
    }

    public static func defaultMaterial(): Material {
        Material()
    }

    public func toString(): String {
        "Material(${this.color}, wireframe=${this.wireframe}, lighting=${this.lighting})"
    }
}

public class Mesh {
    public let geometry: Geometry
    public let material: Material

    public init(geometry: Geometry, material!: Material = Material()) {
        this.geometry = geometry
        this.material = material
    }

    public func withMaterial(material: Material): Mesh {
        Mesh(this.geometry, material: material)
    }

    public func vertexCount(): Int64 { this.geometry.vertices.size }
    public func triangleCount(): Int64 { this.geometry.triangleCount() }
}

public class Points {
    public let positions: Array<Point3>
    public let material: Material

    public init(positions: Array<Point3>, material!: Material = Material()) {
        this.positions = positions
        this.material = material
    }
}

public class Line {
    public let points: Array<Point3>
    public let closed: Bool
    public let material: Material

    public init(points: Array<Point3>, closed!: Bool = false, material!: Material = Material()) {
        this.points = points
        this.closed = closed
        this.material = material
    }
}

public class Sprite {
    public let center: Point3
    public let width: Float64
    public let height: Float64
    public let material: Material

    public init(center: Point3, width: Float64, height: Float64, material!: Material = Material()) {
        if (width <= 0.0 || height <= 0.0) {
            throw GfxException(GfxErrorKind.InvalidArgument, "Sprite 尺寸必须为正")
        }
        this.center = center
        this.width = width
        this.height = height
        this.material = material
    }
}

public class MeshCache {
    let entries = HashMap<String, Mesh>()
    let order = ArrayList<String>()
    public let maxEntries: Int64
    public var hits: Int64 = 0
    public var misses: Int64 = 0

    public init(maxEntries!: Int64 = 128) {
        this.maxEntries = if (maxEntries < 1) { 1 } else { maxEntries }
    }

    public func getOrCreate(key: String, factory: () -> Mesh): Mesh {
        match (this.entries.get(key)) {
            case Some(mesh) =>
                this.hits += 1
                mesh
            case None =>
                this.misses += 1
                let mesh = factory()
                this.entries.add(key, mesh)
                this.order.add(key)
                while (this.order.size > this.maxEntries) {
                    let evict = this.order.remove(at: 0)
                    this.entries.remove(evict)
                }
                mesh
        }
    }

    public func clear(): Unit {
        this.entries.clear()
        this.order.clear()
    }

    public func size(): Int64 {
        this.entries.size
    }
}

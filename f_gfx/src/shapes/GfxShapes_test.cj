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

import std.math.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*

func nearS(a: Float64, b: Float64, eps!: Float64 = 1e-6): Bool {
    absF(a - b) <= eps
}

func throwsInvalid<T>(fn: () -> T): Bool {
    try {
        fn()
        false
    } catch (e: GfxException) {
        e.kind.toString() == "InvalidArgument"
    }
}

@Test
public class GfxShapesTest {
    @TestCase
    public func basic2DShapes(): Unit {
        let c = circle(Point2(5.0, 5.0), 3.0)
        let cp = c.flatten(tolerance: 0.1)
        let first = cp[0]
        let last = cp[cp.size - 1]
        @Assert(nearS(first.x, last.x, eps: 1e-6) && nearS(first.y, last.y, eps: 1e-6))
        let b = c.bounds()
        match (b) {
            case Some(r) => @Assert(nearS(r.width, 6.0, eps: 1e-2) && nearS(r.height, 6.0, eps: 1e-2))
            case None => @Assert(false)
        }
        @Assert(throwsInvalid({ => circle(Point2(0.0, 0.0), -1.0) }))
        @Assert(throwsInvalid({ => rect(0.0, 0.0, -2.0, 1.0) }))

        let a1 = arc(Point2(0.0, 0.0), 10.0, 0.0, Float64.getPI() / 2.0)
        let a2 = arcFromEndpoints(Point2(0.0, 0.0), 10.0, Point2(10.0, 0.0), Point2(0.0, 10.0))
        let a3 = arcThroughPoints(Point2(10.0, 0.0), Point2(10.0 / sqrt(2.0), 10.0 / sqrt(2.0)), Point2(0.0, 10.0))
        let p1 = a1.flatten(tolerance: 0.1)
        let p2 = a2.flatten(tolerance: 0.1)
        let p3 = a3.flatten(tolerance: 0.1)
        let mid1 = p1[p1.size / 2]
        let mid2 = p2[p2.size / 2]
        let mid3 = p3[p3.size / 2]
        @Assert(nearS(mid1.x, mid2.x, eps: 1e-2) && nearS(mid1.y, mid2.y, eps: 1e-2))
        @Assert(nearS(mid1.x, mid3.x, eps: 1e-1) && nearS(mid1.y, mid3.y, eps: 1e-1))

        let poly = polygon([Point2(0.0, 0.0), Point2(4.0, 0.0), Point2(4.0, 3.0)])
        let pp = poly.flatten()
        @Assert(nearS(pp[0].x, pp[pp.size - 1].x) && nearS(pp[0].y, pp[pp.size - 1].y))

        let rr = roundedRect(0.0, 0.0, 20.0, 10.0, 8.0)
        let rrb = rr.bounds()
        match (rrb) {
            case Some(r) => @Assert(nearS(r.width, 20.0, eps: 1e-3) && nearS(r.height, 10.0, eps: 1e-3))
            case None => @Assert(false)
        }
        // 圆角半径裁剪到短边一半：用中心点是否在形状内间接确认不越界（bounds 即可）
        @Assert(nearS(rr.flatten(tolerance: 0.1)[0].x, 5.0, eps: 1e-3))
    }

    @TestCase
    public func curves2D(): Unit {
        let s = sineWave(2.0, 10.0)
        let sp = s.flatten()
        @Assert(nearS(sp[0].y, 0.0, eps: 1e-6))
        let sb = s.bounds()
        match (sb) {
            case Some(r) => @Assert(nearS(r.width, 10.0, eps: 1e-3) && nearS(r.height, 4.0, eps: 1e-2))
            case None => @Assert(false)
        }
        let sw = squareWave(1.0, 10.0, duty: 0.25)
        let swp = sw.flatten()
        var hiLen = 0.0
        for (i in 1..swp.size) {
            if (nearS(swp[i].y, 1.0) && nearS(swp[i - 1].y, 1.0)) {
                hiLen += absF(swp[i].x - swp[i - 1].x)
            }
        }
        @Assert(nearS(hiLen, 2.5, eps: 1e-2))
        @Assert(throwsInvalid({ => squareWave(1.0, 10.0, duty: 1.5) }))
        @Assert(throwsInvalid({ => squareWave(1.0, 10.0, duty: -0.1) }))

        let para = parabola(1.0, start: -1.0, end: 1.0)
        let pb = para.bounds()
        match (pb) {
            case Some(r) => @Assert(nearS(r.width, 2.0, eps: 1e-3) && nearS(r.height, 1.0, eps: 1e-2))
            case None => @Assert(false)
        }
        let h1 = hyperbola(1.0, 1.0, branches: Both)
        let h2 = hyperbola(1.0, 1.0, branches: Right)
        @Assert(h1.flatten().size > h2.flatten().size)
        let par = parametric({ t => Point2(t, t * t) }, start: -1.0, end: 1.0, segments: 32)
        let pp = par.flatten()
        @Assert(nearS(pp[0].x, -1.0) && nearS(pp[0].y, 1.0) && nearS(pp[pp.size - 1].x, 1.0))
        let bz = bezier([Point2(0.0, 0.0), Point2(3.0, 6.0), Point2(6.0, 0.0), Point2(9.0, 3.0), Point2(12.0, 0.0)], segments: 32)
        let bp = bz.flatten()
        @Assert(nearS(bp[0].x, 0.0) && nearS(bp[bp.size - 1].x, 12.0))
        let step = stepLine([Point2(0.0, 0.0), Point2(4.0, 4.0)])
        @Assert(step.flatten().size >= 3)
    }

    @TestCase
    public func shapes3DBasicAndValidation(): Unit {
        let pl = plane(Point3(0.0, 0.0, 0.0), Vec3(1.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
        @Assert(pl.triangleCount() == 2 && pl.vertexCount() == 4)
        @Assert(nearS(pl.geometry.vertices[0].normal.z, 1.0))
        let b = box(2.0, 3.0, 4.0)
        @Assert(b.vertexCount() == 8 && b.triangleCount() == 12)
        @Assert(throwsInvalid({ => polygon3([Point3(0.0, 0.0, 0.0), Point3(1.0, 0.0, 0.0), Point3(0.0, 1.0, 0.0), Point3(0.0, 0.0, 1.0)]) }))
        @Assert(throwsInvalid({ => polyhedron([Point3(0.0, 0.0, 0.0), Point3(1.0, 0.0, 0.0), Point3(0.0, 1.0, 0.0), Point3(0.0, 0.0, 1.0)], [[0, 1, 9], [0, 1, 2], [0, 2, 3], [1, 2, 3]]) }))
        @Assert(prism(5, 1.0, 2.0).triangleCount() > 0)
        @Assert(pyramid(4, 1.0, 2.0).triangleCount() > 0)
        for (kind in [Tetrahedron, Cube, Octahedron, Icosahedron, Dodecahedron]) {
            let m = regularPolyhedron(kind)
            @Assert(m.triangleCount() > 0 && m.vertexCount() >= 4)
        }
        let box2 = regularPolyhedron(Cube)
        @Assert(box2.vertexCount() == 8 && box2.triangleCount() == 12)
    }

    @TestCase
    public func surfacesAndNormals(): Unit {
        let c = Point3(0.0, 0.0, 0.0)
        let sph = sphere(c, 1.0, segmentsU: 64, segmentsV: 33)
        @Assert(sph.triangleCount() == 4096)
        @Assert(sph.vertexCount() == 64 * 33)
        for (v in sph.geometry.vertices) {
            let r = Vec3(v.position.x, v.position.y, v.position.z).length()
            @Assert(absF(r - 1.0) <= 1e-6)
        }
        let el = ellipsoid(c, 2.0, 1.0, 3.0)
        @Assert(el.triangleCount() > 0)
        @Assert(cylinder(c, 1.0, 2.0).triangleCount() > 0)
        @Assert(cone(c, 1.0, 2.0).triangleCount() > 0)
        let par = paraboloid({ x, y => x * x + y * y }, start: -1.0, end: 1.0, segments: 6)
        @Assert(par.triangleCount() > 0)
        for (v in par.geometry.vertices) {
            @Assert(nearS(v.position.y, v.position.x * v.position.x + v.position.z * v.position.z, eps: 1e-6))
        }
        @Assert(hyperboloid(1.0, 1.0, 1.0, sheets: Single).triangleCount() > 0)
        @Assert(hyperboloid(1.0, 1.0, 1.0, sheets: Double).triangleCount() > 0)
        @Assert(torus(c, 2.0, 0.5).triangleCount() > 0)
        @Assert(throwsInvalid({ => torus(c, 0.0, 0.5) }))
        @Assert(throwsInvalid({ => torus(c, 2.0, 0.0) }))
        let surf = surface({ u, v => Point3(u, v, sin(u) * cos(v)) }, 0.0, 2.0, 0.0, 2.0, tolerance: Some(0.5))
        let surfFine = surface({ u, v => Point3(u, v, sin(u) * cos(v)) }, 0.0, 2.0, 0.0, 2.0, tolerance: Some(0.05))
        @Assert(surfFine.triangleCount() > surf.triangleCount())
        let hf = heightField({ x, y => x * x + y * y }, -1.0, 1.0, -1.0, 1.0, segmentsX: 4, segmentsY: 4)
        @Assert(hf.triangleCount() > 0)
    }

    @TestCase
    public func materialAndMeshCache(): Unit {
        let g = sphere(Point3(0.0, 0.0, 0.0), 1.0, segmentsU: 8, segmentsV: 5)
        let colored = g.withMaterial(Material(color: Color.RED, wireframe: false, lighting: false))
        let wire = g.withMaterial(Material(color: Color.BLUE, wireframe: true, lighting: true))
        @Assert(g.material.lighting)
        @Assert(nearS(colored.material.color.red, 1.0) && nearS(colored.material.color.blue, 0.0) && !colored.material.lighting)
        @Assert(wire.material.wireframe && nearS(wire.material.color.blue, 1.0))
        @Assert(colored.triangleCount() == g.triangleCount() && wire.triangleCount() == g.triangleCount())

        let cache = MeshCache(maxEntries: 2)
        let built = [0]
        let make = { => built[0] += 1; sphere(Point3(0.0, 0.0, 0.0), 1.0, segmentsU: 4, segmentsV: 3) }
        let m1 = cache.getOrCreate("a", make)
        let m2 = cache.getOrCreate("a", make)
        @Assert(built[0] == 1 && cache.hits == 1 && cache.misses == 1)
        @Assert(m1.triangleCount() == m2.triangleCount())
        let _ = cache.getOrCreate("b", make)
        let _ = cache.getOrCreate("c", make)
        @Assert(cache.size() == 2)
    }

    @TestCase
    public func entitiesAndSpriteValidation(): Unit {
        let pts = Points([Point3(0.0, 0.0, 0.0), Point3(1.0, 0.0, 0.0)])
        @Assert(pts.positions.size == 2)
        let ln = Line([Point3(0.0, 0.0, 0.0), Point3(1.0, 1.0, 0.0)], closed: true)
        @Assert(ln.closed)
        let sp = Sprite(Point3(0.0, 0.0, 0.0), 2.0, 3.0)
        @Assert(nearS(sp.width, 2.0))
        @Assert(throwsInvalid({ => Sprite(Point3(0.0, 0.0, 0.0), 0.0, 1.0) }))
    }
}

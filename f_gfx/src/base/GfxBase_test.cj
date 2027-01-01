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
package fountain::f_gfx.base

import std.unittest.*
import std.unittest.testmacro.*

class TrackingGfxResource <: GfxResource {
    var disposed: Bool = false

    init(bytes: Int64) {
        super("tracking", bytes)
    }

    public override func dispose(): Unit {
        this.disposed = true
    }
}

@Test
public class GfxBaseTest {
    @TestCase
    public func errorKindAndMessage(): Unit {
        let e = GfxException(SizeLimit, "too big")
        @Assert(e.kind.toString() == "SizeLimit")
        @Assert(e.message == "too big")
        @Assert(InvalidArgument.toString() == "InvalidArgument")
        @Assert(DecodeFailed.toString() == "DecodeFailed")
    }

    @TestCase
    public func resourceRefCountAndClose(): Unit {
        GfxResourceStats.reset()
        let r = TrackingGfxResource(128)
        @Assert(GfxResourceStats.liveCount == 1)
        @Assert(GfxResourceStats.liveBytes == 128)
        r.retain()
        @Assert(r.refCountValue() == 2)
        r.release()
        @Assert(!r.isClosed() && !r.disposed)
        @Assert(GfxResourceStats.liveCount == 1)
        r.release()
        @Assert(r.isClosed() && r.disposed)
        @Assert(GfxResourceStats.liveCount == 0 && GfxResourceStats.liveBytes == 0)
        r.release()
        @Assert(GfxResourceStats.liveCount == 0)
    }

    @TestCase
    public func resourceCloseIdempotent(): Unit {
        GfxResourceStats.reset()
        let r = TrackingGfxResource(16)
        r.close()
        @Assert(r.isClosed())
        r.close()
        @Assert(GfxResourceStats.liveCount == 0)
    }

    @TestCase
    public func bitmapValidation(): Unit {
        let limits = GfxLimits(maxBitmapPixels: 16)
        var invalid = false
        try {
            Bitmap(0, 4, limits: limits)
        } catch (e: GfxException) {
            invalid = e.kind.toString() == "InvalidArgument"
        }
        @Assert(invalid)
        var tooBig = false
        try {
            Bitmap(5, 5, limits: limits)
        } catch (e: GfxException) {
            tooBig = e.kind.toString() == "SizeLimit"
        }
        @Assert(tooBig)
        let b = Bitmap(2, 2)
        @Assert(b.pixels.size == 16)
    }

    @TestCase
    public func bitmapPixelFillAndBlend(): Unit {
        let b = Bitmap(2, 2)
        b.fill(Rgba8(255, 0, 0))
        @Assert(b.pixel(1, 1) == Rgba8(255, 0, 0))
        b.blend(0, 0, Rgba8(0, 0, 255, alpha: 128))
        let mixed = b.pixel(0, 0)
        @Assert(mixed.alpha == 255)
        @Assert(mixed.red < 140 && mixed.red > 110)
        @Assert(mixed.blue > 110 && mixed.blue < 140)
        b.blend(1, 0, Rgba8(0, 0, 0, alpha: 0))
        @Assert(b.pixel(1, 0) == Rgba8(255, 0, 0))
        let c = Bitmap(2, 2)
        c.blend(0, 0, Rgba8(0, 255, 0, alpha: 0))
        @Assert(c.pixel(0, 0) == Rgba8(0, 0, 0, alpha: 0))
    }

    @TestCase
    public func bitmapOutOfBounds(): Unit {
        let b = Bitmap(1, 1)
        var threw = false
        try {
            b.pixel(1, 0)
        } catch (e: GfxException) {
            threw = e.kind.toString() == "InvalidArgument"
        }
        @Assert(threw)
    }

    @TestCase
    public func limitsBlurRadius(): Unit {
        let limits = GfxLimits(maxBlurRadius: 4, maxGlassNestingDepth: 2)
        limits.validateBlurRadius(4)
        var tooBig = false
        try {
            limits.validateBlurRadius(5)
        } catch (e: GfxException) {
            tooBig = e.kind.toString() == "SizeLimit"
        }
        @Assert(tooBig)
        @Assert(limits.maxGlassNestingDepth == 2)
        @Assert(GFX_DEFAULT_LIMITS.maxGlassNestingDepth == 1)
    }
}

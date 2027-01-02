import { display } from '@kit.ArkUI';
import { start, resize, stop, touch, key, tick, lastMessage } from 'libfountainview.so';

@Entry
@Component
struct Index {
  @State density: number = 1.0;
  @State started: boolean = false;
  @State status: string = '等待 XComponent surface…';
  private controller: XComponentController = new XComponentController();
  private timer: number = -1;
  private surfaceId: string = '';
  private vpW: number = 0;
  private vpH: number = 0;
  private pxW: number = 0;
  private pxH: number = 0;

  aboutToAppear(): void {
    try {
      const d = display.getDefaultDisplaySync();
      this.density = d.densityPixels > 0 ? d.densityPixels : 1.0;
    } catch (e) {
      this.density = 1.0;
    }
  }

  aboutToDisappear(): void {
    this.stopNative();
  }

  private stopNative(): void {
    if (this.timer >= 0) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
    if (this.started) {
      this.started = false;
      try { stop(); } catch (e) {}
    }
  }

  /** 帧循环：上一帧渲染完成后再排下一帧，避免慢帧时定时器回调堆积。 */
  private scheduleTick(): void {
    if (!this.started) { return; }
    this.timer = setTimeout(() => {
      if (!this.started) { return; }
      try { tick(); } catch (e) {}
      this.scheduleTick();
    }, 16);
  }

  /** XComponent 尺寸/窗口尺寸变化：按当前占用区域（vp → 物理像素）启动或触发原生自适应重排。 */
  private syncSize(): void {
    if (!this.surfaceId || this.surfaceId.length === 0 || this.vpW <= 0 || this.vpH <= 0) {
      return;
    }
    const pw: number = Math.round(this.vpW * this.density);
    const ph: number = Math.round(this.vpH * this.density);
    if (pw <= 0 || ph <= 0) {
      return;
    }
    if (!this.started) {
      this.pxW = pw;
      this.pxH = ph;
      this.startNative(this.surfaceId, pw, ph);
      return;
    }
    if (pw === this.pxW && ph === this.pxH) {
      return;
    }
    this.pxW = pw;
    this.pxH = ph;
    try {
      const rc = resize(pw, ph, this.density);
      if (rc !== 0) {
        this.status = 'resize rc=' + rc + ' | ' + this.lastMsg();
      }
    } catch (e) {
      this.status = 'resize 异常: ' + this.errText(e);
    }
  }

  private lastMsg(): string {
    try { return lastMessage(); } catch (e) { return ''; }
  }

  private errText(e: Object): string {
    try {
      const err = e as Error;
      let name = '';
      let msg = '';
      if (err.name !== undefined) { name = err.name; }
      if (err.message !== undefined) { msg = err.message; }
      return name + ': ' + msg;
    } catch (x) {
      return 'unprintable';
    }
  }

  private startNative(surfaceId: string, pw: number, ph: number): void {
    let rc = -999;
    try {
      rc = start(surfaceId, pw, ph, this.density);
    } catch (e) {
      this.status = '异常: ' + this.errText(e) + ' [start=' + (typeof start) + ' sid=' + surfaceId + ']';
      return;
    }
    if (rc === 0) {
      this.started = true;
      this.status = '原生渲染已启动';
      if (this.timer < 0) {
        this.scheduleTick();
      }
    } else {
      this.status = '原生启动失败 rc=' + rc + ' | ' + this.lastMsg();
    }
  }

  private forwardTouch(action: number, e: TouchEvent): void {
    if (!this.started) { return; }
    let x = 0;
    let y = 0;
    if (e.touches.length > 0) {
      x = e.touches[0].x;
      y = e.touches[0].y;
    } else if (e.changedTouches.length > 0) {
      x = e.changedTouches[0].x;
      y = e.changedTouches[0].y;
    } else {
      return;
    }
    touch(action, x * this.density, y * this.density);
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      XComponent({ id: 'fountain', type: XComponentType.SURFACE, controller: this.controller })
        .width('100%')
        .height('100%')
        .focusable(true)
        .onLoad(() => {
          const sid = this.controller.getXComponentSurfaceId();
          if (this.started) {
            // 横竖屏旋转/窗口重建后 surface 重新创建：停止旧会话并按新 surface 重启
            this.stopNative();
          }
          this.surfaceId = sid;
          this.syncSize();
        })
        .onAreaChange((oldValue: Area, newValue: Area) => {
          const w: number = Number(newValue.width);
          const h: number = Number(newValue.height);
          if (w > 0 && h > 0) {
            this.vpW = w;
            this.vpH = h;
            this.syncSize();
          }
        })
        .onDestroy(() => {
          this.stopNative();
        })
        .onTouch((e: TouchEvent) => {
          if (e.type === TouchType.Down) { this.forwardTouch(0, e); }
          else if (e.type === TouchType.Up) { this.forwardTouch(1, e); }
          else if (e.type === TouchType.Move) { this.forwardTouch(2, e); }
          else if (e.type === TouchType.Cancel) { this.forwardTouch(3, e); }
        })
        .onKeyEvent((e: KeyEvent) => {
          if (!this.started) { return; }
          key(e.type === KeyType.Down, e.keyCode);
        })
      if (!this.started) {
        Text(this.status)
          .fontSize(16)
          .fontColor('#C9D6E8')
          .width('92%')
          .maxLines(8)
          .textAlign(TextAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#0B0F17')
  }
}

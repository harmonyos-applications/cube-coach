/**
 * CubeNetView — 魔方展开图（U 上 / L F R B 中排 / D 下）
 * 输入 54 位面贴字符串（U R F D L B 顺序，每面 9 格）。
 */
import { CUBE_FACE_COLORS, BG_COLOR } from '../common/CubeConstants';

@Component
export struct CubeNetView {
  @Prop facelets: string = '';
  @Prop cellSize: number = 24;

  private colorAt(slot: number): string {
    if (this.facelets.length !== 54) {
      return BG_COLOR;
    }
    const c = this.facelets.charAt(slot);
    const col = CUBE_FACE_COLORS[c];
    return col !== undefined ? col : BG_COLOR;
  }

  @Builder
  faceGrid(base: number) {
    Column({ space: 2 }) {
      ForEach([0, 1, 2], (row: number) => {
        Row({ space: 2 }) {
          ForEach([0, 1, 2], (col: number) => {
            Text('')
              .width(this.cellSize)
              .height(this.cellSize)
              .borderRadius(3)
              .backgroundColor(this.colorAt(base + row * 3 + col))
          }, (col: number): string => `c${col}`)
        }
      }, (row: number): string => `r${row}`)
    }
  }

  build() {
    Column({ space: 8 }) {
      this.faceGrid(0)
      Row({ space: 8 }) {
        this.faceGrid(36)
        this.faceGrid(18)
        this.faceGrid(9)
        this.faceGrid(45)
      }
      this.faceGrid(27)
    }
    .alignItems(HorizontalAlign.Center)
  }
}

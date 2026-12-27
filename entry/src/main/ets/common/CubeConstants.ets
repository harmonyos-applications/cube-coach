/**
 * CubeConstants — 全局设计令牌与魔方面颜色映射
 */

/** 六面贴纸颜色（十六进制），键为面色字母 U/R/F/D/L/B */
export const CUBE_FACE_COLORS: Record<string, string> = {
  'U': '#F5F5F5',
  'R': '#E53935',
  'F': '#43A047',
  'D': '#FDD835',
  'L': '#FB8C00',
  'B': '#1E88E5'
};

/** 主题色 */
export const THEME_COLOR: string = '#3D5AFE';
export const BG_COLOR: string = '#F2F3F7';
export const CARD_COLOR: string = '#FFFFFF';
export const TEXT_PRIMARY: string = '#1C1C1E';
export const TEXT_SECONDARY: string = '#8E8E93';

/** 底部 Tab 定义 */
export interface TabItem {
  name: string;
  label: string;
}

export const TAB_ITEMS: TabItem[] = [
  { name: 'home', label: '首页' },
  { name: 'learn', label: '学习' },
  { name: 'train', label: '训练' },
  { name: 'profile', label: '我的' }
];

/** 面色字母序列（调色板顺序） */
export const CUBE_FACE_COLOR_KEYS: string[] = ['U', 'R', 'F', 'D', 'L', 'B'];

/** 求解页路由参数（ScanPage / CameraScanPage → SolvePage）
 *
 * facelets: 54 位面色字母 U/R/F/D/L/B（现有 validateFacelets 校验不变）。
 * centerOrient: 6 位 '0'-'3'，面序 U R F D L B（与 facelets 面序一致）；
 *   数值 = 该面中心图案相对已解位、从该面外侧看顺时针转过的四分之一圈数（mod 4）；
 *   非图案模式恒 '000000'；关闭「图案魔方」开关后按标准传递 '000000'（该关闭操作即按标准魔方求解的退化路径，不校验奇偶、不生成归正段）。
 *   朝向串仅做格式校验（录入页）；偶和可达约束由 SolvePage 对残差权威校验。
 */
export interface SolveInput {
  facelets: string;
  centerOrient: string;
}

/** 训练成绩记录 */
export interface TrainRecord {
  date: string;
  ms: number;
  scramble: string;
}

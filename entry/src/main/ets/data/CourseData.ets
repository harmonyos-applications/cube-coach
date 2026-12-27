/**
 * CourseData — 入门课程（七课）静态数据
 * 课程阶段与求解器 PHASE_NAMES 一一对应。
 */

export interface LessonSection {
  heading: string;
  body: string;
}

export interface Lesson {
  id: number;
  title: string;
  goal: string;
  algHint: string;
  sections: LessonSection[];
}

export const LESSONS: Lesson[] = [
  {
    id: 1,
    title: '第 1 课：底面十字',
    goal: '在底面拼出十字，侧面颜色与中心块对齐',
    algHint: '小花法：先把白色棱块集中到顶面形成"小花"，再逐一翻到底面',
    sections: [
      { heading: '观察', body: '找到四个含底色的棱块，注意它们的侧面颜色，目标是让每个棱块同时贴合底面中心与侧面中心。' },
      { heading: '小花法', body: '把四个底色棱块先聚到顶面，底色朝上，像一朵花。顶面的棱块不会被破坏，可以放心转动侧面。' },
      { heading: '翻入底面', body: '转动顶层，让"花瓣"对准同色中心，然后转动该面 180°，棱块就正确落到十字位置。' },
      { heading: '常见错误', body: '只对齐底色不看侧面颜色，会导致十字歪斜。每次翻入前都确认侧面颜色与中心一致。' }
    ]
  },
  {
    id: 2,
    title: '第 2 课：底面角块',
    goal: '补全第一层的四个角块',
    algHint: '角块在顶层：对准槽位上方后，用"下-转-上"三步插入',
    sections: [
      { heading: '定位', body: '找到一个第一层角块（含底色的角），把它转到顶层，置于目标槽位的正上方，侧面颜色对齐。' },
      { heading: '三种朝向', body: '底色朝右：右面下、顶层转开、右面上；底色朝前：前面下、顶层转开、前面上；底色朝上：先做一次插入把它翻到侧面，再按侧面情况插入。' },
      { heading: '角块在底层', body: '如果角块卡在错误的底层槽位，用同样的三步把它先提到顶层，再重新插入。' }
    ]
  },
  {
    id: 3,
    title: '第 3 课：中层棱块',
    goal: '把不含顶色的四个棱块归位，完成前两层',
    algHint: '右插：U R U\' R\' U\' F\' U F；左插为其镜像',
    sections: [
      { heading: '选棱', body: '在顶层找不含顶色的棱块，转动顶层让它的侧面颜色与中心对齐，判断它要去左槽还是右槽。' },
      { heading: '右插', body: '顶面贴纸颜色指向右侧槽位时：U R U\' R\' U\' F\' U F。' },
      { heading: '左插', body: '顶面贴纸颜色指向左侧槽位时：U\' L\' U L U F U\' F\'。' },
      { heading: '棱块卡错槽', body: '用右插公式把错误棱块顶出到顶层，再重新判断插入。' }
    ]
  },
  {
    id: 4,
    title: '第 4 课：顶面十字',
    goal: '让四个顶色棱块的顶色朝上',
    algHint: 'F R U R\' U\' F\'（L 形）/ F U R U\' R\' F\'（一字形）',
    sections: [
      { heading: '三种形态', body: '顶面棱块顶色朝上的数量只能是 0、2（L 形或一字形）或 4。' },
      { heading: '一字形', body: '把一字形横放（左右方向），做 F U R U\' R\' F\'。' },
      { heading: 'L 形', body: '把 L 形放在左上（九点钟方向），做 F R U R\' U\' F\'。' },
      { heading: '点形', body: '先做任意一次公式变成 L 形或一字形，再做一次完成十字。' }
    ]
  },
  {
    id: 5,
    title: '第 5 课：顶角朝向',
    goal: '让四个顶色角块的顶色全部朝上（顶面同色）',
    algHint: 'Sune：R U R\' U R U2 R\'',
    sections: [
      { heading: '找鱼头', body: '观察顶面角块的顶色分布。已朝上的角块是"鱼眼"，把鱼眼放在左后方做 Sune。' },
      { heading: 'Sune', body: 'R U R\' U R U2 R\'，一次不行就调整顶层位置再做。' },
      { heading: '反 Sune', body: 'R U2 R\' U\' R U\' R\'，处理镜像情形。' },
      { heading: '特殊情况', body: '没有角块朝上时，任意方向做一次 Sune，会出现鱼头后再继续。' }
    ]
  },
  {
    id: 6,
    title: '第 6 课：顶棱归位',
    goal: '让四个顶层棱块与侧面中心颜色一致',
    algHint: 'Ua：R U\' R U R U R U\' R\' U\' R2',
    sections: [
      { heading: '先对齐', body: '转动顶层，让尽可能多的棱块侧面颜色与中心一致。至少能对齐一个。' },
      { heading: '三棱轮换', body: '把已对齐的棱块放在后面，其余三个需要轮换：顺时针用 Ua，逆时针用 Ub（Ua 的逆公式）。' },
      { heading: '判断方向', body: '看任意一个未归位棱块应该去的位置方向，确定轮换方向后套用公式。' }
    ]
  },
  {
    id: 7,
    title: '第 7 课：顶角归位',
    goal: '最后四个角块归位，魔方复原',
    algHint: 'A-perm：R\' F R\' B2 R F\' R\' B2 R2',
    sections: [
      { heading: '找归位角', body: '检查四个顶角，至少有一个已经在正确位置（不论朝向）。把它放在右前方。' },
      { heading: '三角轮换', body: '其余三个角块需要轮换时，用 A-perm 或其逆公式完成。' },
      { heading: '完成', body: '角块归位后若朝向不对，回到第 5 课的方法调整，即可完成复原！' }
    ]
  }
];

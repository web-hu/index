/**
 * Ledger · M1 可交互原型
 * 目标不是"看起来像"，而是把 M1 的状态机跑通：
 *   记账 → pending（数字立刻变）→ 10s 窗口撤销 / 到期提交 → 冷启动补提交
 *   预算三档、退款冲减、批量、软删、深浅色、空态/加载/出错/超长/离线
 */
(function () {
  'use strict';
  const C = window.LedgerCore;

  const KEY = 'ledger.m1.v2';
  const uid = (p) => (p || '') + Math.random().toString(36).slice(2, 9) + Date.now().toString(36).slice(-3);
  const esc = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (m) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[m]));
  const pad2 = (n) => String(n).padStart(2, '0');
  const hhmm = (iso) => { const d = new Date(iso); return `${pad2(d.getHours())}:${pad2(d.getMinutes())}`; };
  const dayLabel = (iso) => { const d = new Date(iso); return `${d.getMonth() + 1}月${d.getDate()}日`; };
  const weekday = (iso) => '周' + '日一二三四五六'[new Date(iso).getDay()];

  // ---------------- 种子 ----------------
  function minutesAgoSafe(m) {
    const now = Date.now();
    const midnight = new Date().setHours(0, 0, 0, 0);
    const elapsed = Math.floor((now - midnight) / 60000);
    const use = Math.min(m, Math.max(1, elapsed - 1));
    return new Date(now - use * 60000).toISOString();
  }
  function pastAt(days, h, m) {
    const d = new Date();
    d.setDate(d.getDate() - days);
    d.setHours(h, m, 0, 0);
    if (d.getTime() > Date.now()) d.setDate(d.getDate() - 1);
    return d.toISOString();
  }

  function daysAgo(n, h, m) {
    const d = new Date();
    d.setDate(d.getDate() - n);
    d.setHours(h == null ? 12 : h, m == null ? 0 : m, 0, 0);
    return d.toISOString();
  }

  function seed() {
    const now = new Date();
    const cats = [
      { id: 'c_food', name: '餐饮', icon: '🍜', color: '#FF6B4A', direction: 'expense' },
      { id: 'c_transport', name: '交通', icon: '🚌', color: '#7FB6A8', direction: 'expense' },
      { id: 'c_shopping', name: '购物', icon: '🛍', color: '#FFB199', direction: 'expense' },
      { id: 'c_home', name: '居住', icon: '🏠', color: '#C9C2B6', direction: 'expense' },
      { id: 'c_fun', name: '娱乐', icon: '🎬', color: '#4A6FA5', direction: 'expense' },
      { id: 'c_coffee', name: '咖啡', icon: '☕', color: '#3E8E7E', direction: 'expense' },
      { id: 'c_health', name: '医疗', icon: '💊', color: '#8FA8D4', direction: 'expense' },
      { id: 'c_study', name: '学习', icon: '📚', color: '#1F6F5C', direction: 'expense' },
      { id: 'c_other', name: '其他', icon: '📦', color: '#9E9E9E', direction: 'expense' },
      { id: 'c_salary', name: '工资', icon: '💰', color: '#4A6FA5', direction: 'income' },
      { id: 'c_parttime', name: '兼职', icon: '🧩', color: '#6C8FC4', direction: 'income' },
    ];
    const accounts = [
      { id: 'a_alipay', bookId: 'b1', type: 'alipay', name: '支付宝', initialBalanceCents: 120000, includeInNetWorth: true },
      { id: 'a_debit', bookId: 'b1', type: 'debit', name: '招商储蓄卡', initialBalanceCents: 865000, includeInNetWorth: true },
      { id: 'a_credit', bookId: 'b1', type: 'credit', name: '中信信用卡', initialBalanceCents: 0, includeInNetWorth: true, billingDay: 5, dueDay: 25, creditLimitCents: 5000000 },
      { id: 'a_cash', bookId: 'b1', type: 'cash', name: '现金', initialBalanceCents: 20000, includeInNetWorth: true },
      { id: 'a_invest', bookId: 'b1', type: 'invest', name: '指数基金', initialBalanceCents: 500000, includeInNetWorth: true },
      { id: 'a_travel', bookId: 'b2', type: 'cash', name: '旅行钱包', initialBalanceCents: 30000, includeInNetWorth: true },
    ];
    const mk = (o) => Object.assign({
      id: uid('t_'), clientId: uid('c_'), bookId: 'b1', type: 'expense', amountCents: 0,
      accountId: 'a_alipay', categoryId: 'c_food', occurredAt: minutesAgoSafe(40), createdAt: minutesAgoSafe(40),
      note: '', tags: [], status: 'posted', isRefund: false, reimburseStatus: 'none',
      deletedAt: null, visibility: 'private', createdDevice: 'this-device',
    }, o);

    const txns = [
      mk({ amountCents: 2800, categoryId: 'c_coffee', accountId: 'a_alipay', note: '瑞幸 生椰拿铁', occurredAt: minutesAgoSafe(45) }),
      mk({ amountCents: 4200, categoryId: 'c_food', accountId: 'a_alipay', note: '公司楼下 番茄牛腩饭', occurredAt: minutesAgoSafe(20), reimburseStatus: 'pending', tags: ['t_work'] }),
      mk({ amountCents: 16800, categoryId: 'c_shopping', accountId: 'a_credit', note: '盒马 周末采购', occurredAt: pastAt(1, 18, 20), tags: ['t_home'] }),
      mk({ amountCents: 600, categoryId: 'c_transport', accountId: 'a_alipay', note: '地铁', occurredAt: pastAt(2, 8, 40) }),
      mk({ amountCents: 260000, categoryId: 'c_home', accountId: 'a_debit', note: '房租', occurredAt: pastAt(3, 10, 0), isAuto: true }),
      mk({ amountCents: 900000, type: 'income', categoryId: 'c_salary', accountId: 'a_debit', note: '12 月工资', occurredAt: pastAt(5, 9, 0) }),
      mk({ amountCents: 32000, categoryId: 'c_shopping', accountId: 'a_credit', note: '淘宝 冬季外套', occurredAt: pastAt(7, 21, 10) }),
      mk({ amountCents: 2500, categoryId: 'c_fun', accountId: 'a_credit', note: '视频会员', occurredAt: pastAt(9, 20, 0) }),
    ];

    return {
      version: 2,
      settings: { theme: 'light', activeBook: 'b1', lastAccount: 'a_alipay', lastCategory: 'c_food' },
      books: [
        { id: 'b1', name: '个人账本', type: 'personal', currency: 'CNY', ownerId: 'device-local' },
        { id: 'b2', name: '旅行账本', type: 'travel', currency: 'CNY', ownerId: 'device-local' },
      ],
      accounts,
      categories: cats,
      tags: [
        { id: 't_work', bookId: 'b1', name: '出差', color: '#4A6FA5', useCount: 3 },
        { id: 't_home', bookId: 'b1', name: '家庭', color: '#1F6F5C', useCount: 8 },
        { id: 't_friend', bookId: 'b1', name: '和朋友', color: '#FF6B4A', useCount: 2 },
      ],
      transactions: txns,
      budgets: [{ id: 'bud_1', bookId: 'b1', scope: 'total', periodKey: C.monthKey(now), amountCents: 400000 }],
      templates: [
        { id: 'tp_1', bookId: 'b1', name: '早餐', amountCents: 800, categoryId: 'c_food', accountId: 'a_alipay', note: '', sort: 0 },
        { id: 'tp_2', bookId: 'b1', name: '地铁', amountCents: 400, categoryId: 'c_transport', accountId: 'a_alipay', note: '', sort: 1 },
        { id: 'tp_3', bookId: 'b1', name: '咖啡', amountCents: 2800, categoryId: 'c_coffee', accountId: 'a_alipay', note: '', sort: 2 },
        { id: 'tp_4', bookId: 'b1', name: '午饭', amountCents: 3500, categoryId: 'c_food', accountId: 'a_alipay', note: '', sort: 3 },
        { id: 'tp_5', bookId: 'b1', name: '房租', amountCents: 260000, categoryId: 'c_home', accountId: 'a_debit', note: '', sort: 4 },
      ],
      recurring: [
        { id: 'r_1', bookId: 'b1', name: '网易云音乐会员', amountCents: 1500, categoryId: 'c_fun', accountId: 'a_alipay', cycle: 'monthly', autoPost: false, nextRunAt: daysAgo(-1, 9, 0), status: 'active' },
      ],
      pendingItems: [
        { id: 'p_1', bookId: 'b1', type: 'recurring_due', refId: 'r_1', status: 'open', createdAt: daysAgo(1, 9, 0), payload: { name: '网易云音乐会员', amountCents: 1500 } },
        { id: 'p_2', bookId: 'b1', type: 'overdue_card', refId: 'a_credit', status: 'open', createdAt: daysAgo(2, 9, 0), payload: { name: '中信信用卡', dueCents: 51300, dueDay: 25 } },
        { id: 'p_3', bookId: 'b1', type: 'conflict', refId: 't_x', status: 'open', createdAt: daysAgo(0, 8, 0), payload: { note: 'iPad 与 手机同时修改「盒马 周末采购」' } },
      ],
      syncQueue: [],
      devices: [{ id: 'this-device', name: 'iPhone 15', platform: 'ios', lastActiveAt: daysAgo(0, 12, 0), tokenScope: 'write' }],
    };
  }

  // ---------------- 状态 ----------------
  function load() {
    try {
      const raw = localStorage.getItem(KEY);
      if (!raw) return null;
      const s = JSON.parse(raw);
      if (!s || !s.books) return null;
      return s;
    } catch (e) { return null; }
  }
  let S = load() || seed();
  S.settings = Object.assign({ theme: 'light', activeBook: 'b1', lastAccount: 'a_alipay', lastCategory: 'c_food' }, S.settings || {});
  if (!S.syncQueue) S.syncQueue = [];
  if (!S.pendingItems) S.pendingItems = [];

  let U = {
    page: 'home', sheet: null, mode: 'normal',
    theme: S.settings.theme, activeBook: S.settings.activeBook,
    entry: null, editingId: null,
    detailId: null,
    filter: {},
    selecting: false, batch: [],
    share: { showAmount: false, variant: 0 },
    undo: null, undoPicker: false,
    toast: null, toastUntil: 0,
    scroll: {},
    lastNums: null,
    tagDraft: '', refundDraft: '', budgetDraft: '', searchDraft: '',
    stack: [],
  };

  function blankEntry(type) {
    return {
      type: type || 'expense',
      amountStr: '',
      categoryId: S.settings.lastCategory || 'c_food',
      accountId: S.settings.lastAccount || 'a_alipay',
      toAccountId: 'a_debit',
      note: '',
      noteOpen: false,
      tplId: null,
      pickAccount: false,
    };
  }

  // ---------- 冷启动：pending 绝不跨会话存活 ----------
  function coldStartSweep() {
    const now = Date.now();
    let swept = 0;
    for (const t of S.transactions) {
      if (t.status === 'pending') {
        const age = now - new Date(t.createdAt).getTime();
        if (age > C.RULES.UNDO_WINDOW_MS) {
          t.status = 'posted';
          S.syncQueue.push({ id: uid('q_'), entity: 'transactions', entityId: t.id, op: 'upsert', enqueuedAt: new Date().toISOString() });
          swept++;
        }
      }
    }
    if (swept) { persist(); U.toast = `已补提交 ${swept} 笔上此前的记账`; U.toastUntil = now + 2600; }
    return swept;
  }

  function persist() {
    try { localStorage.setItem(KEY, JSON.stringify(S)); } catch (e) { /* 配额满时静默，本地仍可用 */ }
  }

  // ---------------- 视图状态（状态矩阵注入） ----------------
  const OVF_TXN = {
    id: 't_overflow', clientId: 'c_overflow', bookId: 'b1', type: 'expense',
    amountCents: 999999999, accountId: 'a_credit', categoryId: 'c_shopping',
    occurredAt: new Date().toISOString(), createdAt: new Date().toISOString(),
    note: '这是一条用于验证超长状态的真实边界：备注两百字。双十二那天把未来三个月的日用品一次性买齐，包括纸巾、洗衣液、猫砂、狗粮、牙膏、洗发水、沐浴露、垃圾袋、保鲜膜、一次性手套、拖把头、厨房纸、洗手液、护手霜、身体乳、防晒霜、卸妆水、棉签、指甲刀、雨伞、插线板、数据线、充电头、收纳箱、衣架、拖鞋、毛巾、浴巾、枕头套、床单、被套、锅铲、砧板、保温杯、饭盒、餐具套装、清洁喷雾、除螨仪滤芯、空气炸锅纸、烘焙硅油纸、锡纸、保鲜盒、密封夹、量杯、打蛋器、刮刀、厨房剪刀、削皮器、刨丝器、沥水篮、洗菜盆、调味罐、油壶、米桶、垃圾袋收纳盒、冰箱贴、挂钩、置物架、鞋架、晾衣架、衣橱除湿盒、香薰、蜡烛、灯串、花瓶、绿植、花盆、营养土、喷壶、园艺剪、手套、围裙、隔热垫、桌布、餐垫、杯垫、抱枕、毯子、地毯、窗帘、遮光布、门帘、沙发套、床笠、枕芯、被芯、四件套、夏凉被、电热毯、暖水袋、加湿器、净化器滤网、除湿机、风扇罩、空调罩、遥控器收纳、电池、灯泡、灯带、插座、转换插头、网线、路由器、信号放大器、摄像头、门铃、锁芯、工具箱、螺丝刀、锤子、扳手、钳子、卷尺、胶带、强力胶、扎带、绳子、挂钩夹、晾衣绳、衣架夹、防尘罩、鞋撑、除味喷雾、衣物柔顺剂、洗衣凝珠、消毒液、漂白剂、去污膏、除霉剂、玻璃水、洁厕灵、管道疏通剂、杀虫剂、粘鼠板、蚊香、花露水、驱蚊液、电蚊拍、灭蚊灯、蟑螂药、防潮垫、密封罐、真空袋、压缩袋、收纳袋、整理箱、抽屉分隔、标签纸、记号笔、剪刀、美工刀、胶水、订书机、回形针、文件夹、文件袋、笔记本、便利贴、日历、相框、装饰画、挂钟、镜子、梳子、发夹、皮筋、化妆包、洗漱包、旅行装瓶、分装瓶、牙刷、牙膏、漱口水、牙线、剃须刀、修甲套装、棉柔巾、湿巾、纸巾盒、垃圾桶、垃圾袋、拖把、扫把、簸箕、抹布、海绵、钢丝球、洗锅刷、沥水架、碗架、筷子筒、调料盒、保鲜膜切割器、开瓶器、削皮刀、磨刀器、砧板架、锅盖架、隔热手套、围裙、袖套、口罩、手套、雨衣、鞋套、防尘布、防雨罩、坐垫、靠垫、腰靠、颈枕、眼罩、耳塞、行李牌、收纳包、压缩毛巾、一次性内裤、旅行枕、转换插座、充电宝、数据线收纳、耳机盒、手机支架、车载支架、防晒帘、遮阳挡、方向盘套、脚垫、后备箱垫、车载垃圾桶、车载香薰、玻璃水、洗车巾、车蜡、补漆笔、划痕蜡、轮胎蜡、胎压计、充气泵、搭电线、拖车绳、反光三角、灭火器、急救包、安全锤、破窗器、手电筒、应急灯、蜡烛、火柴、打火机、防水袋、证件包、护照夹、钱包、卡包、钥匙扣、行李秤、打包带、封箱器、纸箱、气泡膜、珍珠棉、胶带座、记号笔、标签贴、快递袋、文件盒、档案袋、印章、印泥、计算器、鼠标垫、键盘膜、屏幕清洁、除尘刷、吹气球、气吹、镜头纸、擦镜布、防丢器、追踪器、定位器、门磁、传感器、网关、开关面板、遥控器、电池、充电座、收纳盒、线材整理、理线器、扎带、魔术贴、双面胶、无痕钉、膨胀螺丝、膨胀管、玻璃胶、密封条、防撞条、护角、门吸、合页、把手、锁扣、门铃、猫眼、防盗链、安全门卡、窗户限位、纱窗、密封毛条、挡水条、地漏盖、水龙头、花洒、软管、角阀、生料带、扳手、管钳、疏通器、皮搋子、马桶刷、马桶垫、浴帘、浴帘杆、防滑垫、洗澡刷、搓澡巾、浴球、沐浴球、起泡网、洗发水、护发素、发膜、精油、身体乳、护手霜、足膜、磨砂膏、浴盐、泡澡球、浴缸枕、置物架、牙刷架、毛巾架、纸巾架、挂钩、拖鞋、浴袍、睡衣、家居服、袜子、内衣、收纳篮、脏衣篮、洗衣袋、洗衣网、晾衣夹、衣架、裤架、领带架、腰带架、鞋拔、鞋刷、鞋油、鞋垫、除臭球、干燥剂、樟脑丸、防蛀片、香樟木、衣柜香薰、抽屉垫、分隔板、收纳箱、真空压缩袋、被子收纳袋、衣物防尘罩、西装袋、礼服袋、鞋盒、透明鞋盒、收纳凳、储物凳、床底收纳、缝隙收纳、门后挂袋、墙面挂袋、冰箱收纳盒、鸡蛋盒、保鲜盒、密封罐、调料罐、米箱、面桶、油壶、酱油壶、醋壶、纸巾盒、垃圾袋盒、洗碗布、洗碗刷、沥水篮、洗菜篮、水果盘、菜盘、汤碗、饭碗、筷子、勺子、叉子、刀具、砧板、锅具、平底锅、炒锅、汤锅、奶锅、蒸锅、电饭煲、电压力锅、空气炸锅、烤箱、微波炉、破壁机、豆浆机、榨汁机、咖啡机、烧水壶、保温壶、水杯、茶杯、酒杯、吸管杯、运动水壶、便当盒、保温饭盒、冰袋、保鲜冰盒、烘焙模具、烤盘、油纸、锡纸、裱花袋、打蛋器、刮刀、量勺、厨房秤、温度计、计时器、围裙、隔热垫、手套、口罩、一次性手套、保鲜膜、保鲜袋、铝箔纸、吸油纸、厨房纸、湿巾、抹布、海绵、钢丝球、洗锅刷、清洁剂、去油剂、消毒液、洗手液、洗洁精、洗衣液、柔顺剂、漂白水、除菌液、除霉剂、去污粉、小苏打、白醋、柠檬酸、管道疏通、杀虫剂、蟑螂药、蚊香、花露水、驱蚊液、电蚊液、粘鼠板、捕蝇器、灭蚊灯、电蚊拍、苍蝇贴、老鼠夹、防潮剂、干燥剂、除湿盒、活性炭、竹炭包、空气清新剂、香薰蜡烛、藤条香薰、精油、扩香石、香包、衣柜香片、车载香薰、鞋柜除味、冰箱除味、垃圾桶除味、宠物除味、猫砂、猫砂盆、猫粮、猫罐头、猫条、猫零食、猫抓板、猫爬架、猫窝、猫玩具、逗猫棒、猫梳、猫指甲剪、猫沐浴露、猫毛巾、猫笼、猫包、航空箱、尿垫、狗粮、狗罐头、狗零食、狗咬胶、狗玩具、狗绳、狗项圈、狗窝、狗垫、狗笼、狗厕所、尿垫、拾便袋、宠物湿巾、宠物沐浴露、宠物梳、指甲剪、驱虫药、滴耳液、洗眼液、营养膏、化毛膏、益生菌、钙片、维生素、奶粉、猫草、狗草、自动喂食器、饮水机、滤芯、加热垫、保温灯、温度计、湿度计、监控、定位器、项圈牌、身份牌、牵引绳、胸背带、嘴套、训练器、止吠器、防丢牌、旅行水壶、便携碗、外出包、宠物推车、宠物雨衣、宠物鞋、宠物衣服、宠物帽子、宠物围巾、宠物床、宠物沙发、宠物隧道、宠物球、飞盘、激光笔、猫薄荷、木天蓼、磨牙棒、洁齿骨、洁耳液、护爪霜、宠物牙膏、牙刷、指甲锉、排梳、针梳、开结梳、褪毛梳、洗澡刷、吸水毛巾、吹水机、烘干箱、美容剪、电推剪、剃毛器、围裙、手套、口罩、消毒喷雾、除臭喷雾、地板清洁、笼具清洁、尿垫收纳、猫砂铲、猫砂垫、猫砂桶、垃圾袋、密封桶、空气净化、除螨仪、吸尘器、扫地机、拖地机、洗地机、蒸汽拖把、电动牙刷、冲牙器、水牙线、牙线、漱口水、牙膏、牙刷头、剃须刀、刀头、剃须泡、须后水、修甲刀、指甲锉、死皮剪、美甲灯、指甲油、卸甲水、化妆棉、棉签、粉扑、化妆刷、清洗剂、美妆蛋、睫毛夹、双眼皮贴、假睫毛、胶水、卸妆油、卸妆水、卸妆膏、洗面奶、去角质、面膜、眼膜、唇膜、手膜、足膜、精华、原液、乳液、面霜、眼霜、防晒、隔离、粉底、气垫、遮瑕、散粉、定妆、腮红、高光、修容、眉笔、眼线、眼影、睫毛膏、口红、唇釉、唇膏、香水、身体乳、护手霜、颈霜、精油、发膜、护发精油、洗发水、护发素、头皮精华、生发液、染发剂、烫发水、造型喷雾、发蜡、发泥、定型胶、梳子、卷发棒、直发板、吹风机、理发器、发夹、发圈、发带、发箍、假发、发片、刘海贴、盘发器、编发绳、头绳、抓夹、鲨鱼夹、发簪、发饰、耳环、耳钉、项链、戒指、手链、脚链、手表、手镯、胸针、丝巾、围巾、帽子、手套、袜子、腰带、皮带、包包、钱包、卡包、钥匙包、化妆包、洗漱包、背包、双肩包、单肩包、手提包、斜挎包、腰包、胸包、公文包、旅行包、行李袋、行李箱、登机箱、收纳袋、压缩袋、鞋袋、衣物袋、洗漱包、数码包、线材包、药盒、急救包、证件包、护照夹、机票夹、卡包、零钱包、硬币包、钥匙扣、挂绳、行李牌、打包带、绑带、挂钩、收纳网、固定带、弹力绳、束带、扎带、魔术贴、松紧带、绳子、铁丝、夹子、别针、扣子、拉链、拉链头、纽扣、铆钉、补丁、贴布、布贴、刺绣、徽章、胸牌、挂牌、吊牌、标签、贴纸、胶带、双面胶、无痕胶、蓝丁胶、粘土、橡皮、铅笔、圆珠笔、签字笔、中性笔、荧光笔、马克笔、白板笔、毛笔、墨水、砚台、宣纸、字帖、画册、素描本、水彩、颜料、画笔、画板、画架、调色盘、洗笔筒、画框、相框、相册、照片、打印纸、相纸、卡纸、彩纸、折纸、剪纸、胶棒、剪刀、刻刀、美工刀、刀片、切割垫、尺子、三角尺、圆规、量角器、计算器、算盘、便签、便利贴、记事本、笔记本、活页本、手账、胶带、贴纸、印章、印泥、日期章、装饰章、火漆、蜡封、信封、信纸、明信片、邮票、贺卡、礼品袋、包装纸、丝带、蝴蝶结、礼盒、气球、彩带、拉花、装饰球、灯串、蜡烛、蛋糕、蜡烛台、派对帽、纸杯、纸盘、纸巾、餐具、桌布、背景布、拍照道具、拍立得、相纸、胶卷、相机、镜头、三脚架、云台、稳定器、补光灯、反光板、柔光箱、背景架、引闪器、电池、储存卡、读卡器、相机包、防潮箱、清洁套装、气吹、镜头笔、擦镜布、UV 镜、遮光罩、快门线、遥控器、背带、腕带、快装板、滑轨、麦克风、录音笔、声卡、监听耳机、耳机、耳放、播放器、音箱、功放、线材、插头、转换器、分配器、切换器、延长线、集线器、网卡、路由、中继、天线、机柜、理线架、面板、模块、水晶头、网钳、测线仪、寻线仪、标签机、热缩管、电烙铁、焊锡、吸锡器、万用表、钳形表、示波器、电源、稳压器、UPS、插排、插座、开关、灯座、灯泡、灯管、灯带、射灯、筒灯、轨道灯、吸顶灯、台灯、落地灯、壁灯、镜前灯、小夜灯、感应灯、太阳能灯、手电、头灯、露营灯、氛围灯、投影灯、星空灯、激光灯、霓虹灯、灯牌、灯箱、发光字、招牌、展架、海报、易拉宝、横幅、旗帜、桌旗、绶带、胸花、花环、花束、鲜花、干花、永生花、花瓶、花盆、花架、花土、肥料、杀虫剂、园艺剪、铲子、耙子、水壶、喷壶、滴灌、种子、种球、苗木、多肉、绿植、盆景、苔藓、水草、鱼缸、过滤器、加热棒、氧气泵、灯架、底砂、造景石、沉木、水草泥、鱼粮、鱼药、捞网、温度计、水草剪、镊子、刮藻刀、磁力刷、换水管、水泵、冷水机、蛋分、海盐、比重计、测试剂、珊瑚粮、隔离盒、孵化盒、繁殖盒、鱼捞、鱼袋、保温袋、氧气袋、打包盒、橡皮筋、报纸、泡沫箱、冰袋、干冰、保温箱、冷链、快递、面单、打印机、墨盒、碳粉、硒鼓、纸张、标签纸、热敏纸、收银纸、扫描仪、复印机、传真机、碎纸机、装订机、打孔机、切纸机、塑封机、过塑膜、名片、工牌、制服、工装、反光背心、安全帽、劳保鞋、护目镜、耳塞、口罩、手套、防护服、安全绳、安全带、挂钩、锁扣、登山扣、绳索、扁带、主锁、下降器、上升器、头盔、头灯、护膝、护肘、护腕、护踝、护腰、护肩、护腿、护背、护臀、护颈、护目镜、面罩、雨衣、雨披、雨伞、晴雨伞、遮阳伞、帐篷、天幕、地布、防潮垫、睡袋、枕头、气垫、折叠椅、折叠桌、蛋卷桌、克米特椅、月亮椅、吊床、烧烤架、炭火、点火器、喷枪、气罐、炉头、锅具、餐具、水袋、净水器、过滤器、保温箱、冷藏箱、冰袋、野餐篮、野餐垫、保温壶、水杯、垃圾袋、纸巾、湿巾、驱蚊、防晒、急救包、药品、创可贴、碘伏、纱布、绷带、剪刀、镊子、体温计、退烧贴、感冒药、止痛药、肠胃药、过敏药、眼药水、润喉糖、维生素、钙片、鱼油、益生菌、蛋白粉、代餐、能量胶、盐丸、运动饮料、矿泉水、气泡水、咖啡、茶、牛奶、酸奶、果汁、啤酒、红酒、白酒、清酒、威士忌、调酒、糖浆、冰块、柠檬、薄荷、杯子、吸管、搅拌棒、雪克壶、滤冰器、量酒器、开瓶器、酒塞、醒酒器、酒杯、酒柜、酒架、酒标、酒袋、礼盒。',
    tags: Array.from({ length: 20 }, (_, i) => 't_work'),
    isExpense: true, status: 'posted', deletedAt: null,
  };
  const PEND_TXN = {
    id: 't_pending_demo', clientId: 'c_pending_demo', bookId: 'b1', type: 'expense',
    amountCents: 4200, accountId: 'a_alipay', categoryId: 'c_food',
    occurredAt: new Date().toISOString(), createdAt: new Date(Date.now() - 3000).toISOString(),
    note: '刚记的一笔（窗口内）', tags: [], status: 'pending', isRefund: false, reimburseStatus: 'none', deletedAt: null,
  };

  function vState() {
    if (U.mode === 'empty') {
      return Object.assign({}, S, { transactions: [], budgets: [], pendingItems: [] });
    }
    if (U.mode === 'overflow') {
      return Object.assign({}, S, { transactions: S.transactions.concat([OVF_TXN]) });
    }
    if (U.mode === 'pending') {
      const has = S.transactions.some((t) => t.status === 'pending');
      return Object.assign({}, S, { transactions: has ? S.transactions : S.transactions.concat([PEND_TXN]) });
    }
    return S;
  }

  function bookOf(id) { return S.books.find((b) => b.id === id) || S.books[0]; }
  function catOf(id) { return S.categories.find((c) => c.id === id) || { name: '未分类', icon: '📦', color: '#9E9E9E' }; }
  function accOf(id) { return S.accounts.find((a) => a.id === id) || { name: '未知账户', type: 'cash' }; }
  function tagOf(id) { return S.tags.find((t) => t.id === id) || { name: '标签', color: '#9E9E9E' }; }

  function fitPx(cents, base) {
    const n = C.formatCents(Math.abs(cents)).length;
    if (n <= 6) return base;
    if (n <= 8) return Math.round(base * 0.86);
    if (n <= 10) return Math.round(base * 0.72);
    if (n <= 12) return Math.round(base * 0.58);
    return Math.round(base * 0.46);
  }

  function rollSpan(key, cents, size, cls) {
    const s = C.formatCents(Math.abs(cents));
    const [i, d] = s.split('.');
    const fs = fitPx(cents, size);
    return `<span class="roll ${cls || ''}" data-anim-key="${key}" data-anim-cents="${cents}" style="font-size:${fs}px;line-height:1.15">${cents < 0 ? '<span class="neg">−</span>' : ''}<span class="int">${i}</span><span class="dec">.${d}</span></span>`;
  }

  // ---------------- 数字滚动 400ms ----------------
  function collectNums() {
    return {
      today: C.summarize(vState(), U.activeBook, new Date()).today.net,
      month: C.summarize(vState(), U.activeBook, new Date()).month.remaining,
      available: C.summarize(vState(), U.activeBook, new Date()).available.cents,
    };
  }
  function animateNumbers() {
    const now = collectNums();
    const prev = U.lastNums;
    document.querySelectorAll('[data-anim-key]').forEach((el) => {
      const key = el.dataset.animKey;
      const to = Number(el.dataset.animCents);
      const from = prev && prev[key] != null ? prev[key] : to;
      if (from === to) return;
      const intEl = el.querySelector('.int');
      const decEl = el.querySelector('.dec');
      if (!intEl || !decEl) return;
      const t0 = performance.now();
      const dur = 400;
      const signEl = el.querySelector('.neg');
      function frame(t) {
        const k = Math.min(1, (t - t0) / dur);
        const e = 1 - Math.pow(1 - k, 3);
        const v = Math.round(from + (to - from) * e);
        const s = C.formatCents(Math.abs(v));
        const parts = s.split('.');
        intEl.textContent = parts[0];
        decEl.textContent = '.' + parts[1];
        if (signEl) signEl.style.display = v < 0 ? 'inline' : 'none';
        if (k < 1) requestAnimationFrame(frame);
      }
      requestAnimationFrame(frame);
    });
    U.lastNums = now;
  }

  // ---------------- 通用组件 ----------------
  function toast(text, ms) {
    U.toast = text;
    U.toastUntil = Date.now() + (ms || 2200);
    render();
    setTimeout(() => { if (U.toastUntil <= Date.now()) { U.toast = null; render(); } }, (ms || 2200) + 40);
  }

  function undoBar() {
    if (!U.undo) return '';
    const total = C.RULES.UNDO_WINDOW_MS;
    const left = Math.max(0, total - (Date.now() - U.undo.startedAt));
    const pct = (left / total) * 100;
    const picker = U.undoPicker ? catPickerInline() : '';
    return `
      ${picker}
      <div class="undo" id="undo-bar">
        <div class="msg">${esc(U.undo.label)}</div>
        ${U.undo.canRecat ? `<span class="act" data-act="undo-picker">改分类</span>` : ''}
        <span class="act" data-act="undo-now">撤销</span>
        <div class="prog" style="width:${pct}%"></div>
      </div>`;
  }

  function catPickerInline() {
    const cats = S.categories.filter((c) => c.direction === 'expense').slice(0, 6);
    return `<div class="undo-picker-inline" style="position:absolute;left:12px;right:12px;bottom:78px;z-index:46;background:var(--card);border:1px solid var(--border);border-radius:16px;padding:10px;display:flex;gap:6px;overflow-x:auto">
      ${cats.map((c) => `<button class="chip ${U.entry && U.entry.categoryId === c.id ? 'on' : ''}" data-act="undo-pick-cat" data-id="${c.id}" style="flex:0 0 auto">${c.icon} ${c.name}</button>`).join('')}
    </div>`;
  }

  // ---------------- 首页 ----------------
  function tabBar() {
    const tabs = [
      { key: 'home', label: '首页', icon: '🏠', act: 'go-home' },
      { key: 'list', label: '明细', icon: '🧾', act: 'go-list' },
      { key: 'report', label: '报表', icon: '📊', act: 'go-report' },
      { key: 'me', label: '我的', icon: '👤', act: 'go-me' },
    ];
    return `<nav class="tabbar">${tabs.map((t) => `
      <button class="tab ${U.page === t.key ? 'on' : ''}" data-act="${t.act}">
        <span class="tb-ic">${t.icon}</span><span class="tb-label">${t.label}</span>
      </button>`).join('')}</nav>`;
  }

  function meHTML() {
    const s = C.summarize(S, U.activeBook, new Date());
    const bal = C.accountBalances(S);
    const liquid = S.accounts.filter((a) => !a.deletedAt && ['cash', 'debit', 'alipay', 'wechat', 'credit', 'huabei', 'loan'].includes(a.type));
    const rows = liquid.map((a) => {
      const v = bal[a.id] || 0;
      const neg = v < 0;
      return `<div class="kv-row"><span class="k">${esc(a.name)}</span><span class="v num" style="${neg ? 'color:var(--danger)' : ''}">${neg ? '−' : ''}¥${C.formatCents(Math.abs(v))}</span></div>`;
    }).join('');
    return `<div class="page-head"><span class="h2">我的</span><button class="icon-btn" data-act="search" aria-label="搜索">⌕</button></div>
    <div class="scroll">
      <div class="pad" style="margin-top:16px">
        <div class="card">
          <div class="tri-label">可用余额 <span class="stepper">含全部账本</span></div>
          <div class="cell-val" style="font-size:26px;margin-top:6px">¥${C.formatCents(s.available.cents)}</div>
          <div class="cell-sub" style="margin-top:4px">本期应还 ¥${C.formatCents(s.available.creditDue)}</div>
          <div class="split" style="margin:14px 0"></div>
          <div class="row between">
            <div class="cell"><div class="cell-label">本月支出</div><div class="cell-val" style="font-size:18px">¥${C.formatCents(s.month.spent)}</div></div>
            <div class="cell"><div class="cell-label">本月收入</div><div class="cell-val" style="font-size:18px;color:var(--income)">¥${C.formatCents(s.month.income)}</div></div>
          </div>
        </div>

        <div class="sec-head"><span class="t">账户</span></div>
        <div class="card"><div class="kv">${rows}</div></div>

        <div class="sec-head"><span class="t">账本</span></div>
        <div class="card">
          ${S.books.map((b) => `<div class="kv-row"><span class="k">${esc(b.name)}</span><span class="v">${b.id === U.activeBook ? '<span class="tag">当前</span>' : `<span class="tertiary">${b.type === 'travel' ? '旅行' : '个人'}</span>`}</span></div>`).join('')}
        </div>

        <div class="card" style="margin-top:16px;border-style:dashed">
          <div class="row between">
            <div><div style="font-size:14px;font-weight:600">同步与备份</div><div class="tertiary" style="margin-top:3px">离线可用，联网后自动补传；数据保存在本机浏览器</div></div>
            <span class="state-pill state-calm">已保存</span>
          </div>
        </div>
        <div style="height:100px"></div>
      </div>
    </div>`;
  }

  function homeHTML() {
    const v = vState();
    const s = C.summarize(v, U.activeBook, new Date());
    const allow = C.todayAllowance(v, U.activeBook, new Date());
    const ring = C.budgetRing(v, U.activeBook, new Date());
    const inbox = C.inboxItems(v, U.activeBook, new Date());
    const recent = C.recentTransactions(v, U.activeBook, 3, new Date());
    const book = bookOf(U.activeBook);

    if (U.mode === 'loading') return loadingHome();
    if (U.mode === 'error') return errorHome();

    const triBlock = `
      <div class="tri">
        <div class="tri-label">今天花了 <span class="live-dot"></span></div>
        <div class="tri-main">
          <span class="cur">¥</span>${rollSpan('today', s.today.net, 34)}
        </div>
        <div class="tri-sub">${esc(book.name)}·今天 · ${s.today.count === 0 ? '还没花' : s.today.count + ' 笔'}${s.today.refund > 0 ? ` · 含退款 −${C.formatCents(s.today.refund)}` : ''}</div>
        <div class="split"></div>
        <div class="tri-row">
          <div class="cell">
            <div class="cell-label">${s.month.label} <span class="stepper">${s.month.caliber === 'budget' ? '预算' : '结余'}</span></div>
            <div class="cell-val" style="${s.month.isNegative ? 'color:var(--accent)' : ''}">¥${rollSpan('month', s.month.remaining, 20)}</div>
            <div class="cell-sub">${s.month.caliber === 'budget' ? `预算 ¥${C.formatCents(s.month.budgetCents)} · 已花 ${C.formatCents(s.month.spent)}` : `收入 ${C.formatCents(s.month.income)} · 支出 ${C.formatCents(s.month.spent)}`}</div>
          </div>
          <div class="cell">
            <div class="cell-label">可用余额 <span class="stepper">含全部账本</span></div>
            <div class="cell-val">¥${rollSpan('available', s.available.cents, 20)}</div>
            <div class="cell-sub">${s.available.hasCredit ? `本期应还 ¥${C.formatCents(s.available.creditDue)}` : '本期应还 ¥0.00'}</div>
          </div>
        </div>
      </div>`;

    const allowBlock = allow.hasBudget ? `
      <div class="allow" data-act="open-allowance">
        <div class="top">
          <div>
            <div class="tri-label" style="margin-bottom:2px">今日可花</div>
            <div class="big" style="font-size:${fitPx(allow.perDay, 26)}px">¥${C.formatCents(Math.max(0, allow.perDay))}<small>今天内 · 还剩 ${allow.daysLeft} 天</small></div>
          </div>
          <span class="state-pill state-${allow.state}">${stateText(allow.state)}</span>
        </div>
        <div class="bar">
          <i style="width:${Math.min(100, allow.spentRatio * 100)}%;${allow.state !== 'calm' ? `background:var(--${allow.state === 'over' ? 'danger' : allow.state === 'alert' ? 'accent' : 'warning'})` : ''}"></i>
          <span class="tick" style="left:${(allow.timeRatio * 100).toFixed(1)}%"></span>
        </div>
        <div class="foot"><span>已花 ¥${C.formatCents(allow.spent)} / 预算 ¥${C.formatCents(allow.budgetCents)}</span><span>时间 ${(allow.timeRatio * 100).toFixed(0)}%</span></div>
      </div>` : `
      <div class="prompt-card" data-act="open-budget">
        <div class="avatar-dot">◎</div>
        <div class="txt">
          <div class="t">设个本月预算</div>
          <div class="s">一句话定个数，我帮你拆成每天能花多少</div>
        </div>
        <div class="go">去设置 ›</div>
      </div>`;

    const ringBlock = ring.hasBudget ? `
      <div class="ring-card" data-act="open-allowance">
        <div class="ring-wrap">
          <svg width="84" height="84" viewBox="0 0 84 84">
            <circle cx="42" cy="42" r="35" fill="none" stroke="var(--track)" stroke-width="8"/>
            <circle cx="42" cy="42" r="35" fill="none" stroke="${ring.state === 'over' ? 'var(--danger)' : ring.state === 'alert' ? 'var(--accent)' : ring.state === 'watch' ? 'var(--warning)' : 'var(--primary)'}" stroke-width="8"
              stroke-dasharray="${(Math.min(1, ring.rawSpentRatio) * 219.9).toFixed(1)} 219.9" transform="rotate(-90 42 42)" stroke-linecap="round"/>
            <circle cx="42" cy="42" r="26" fill="none" stroke="var(--text-3)" stroke-width="2" opacity=".5"
              stroke-dasharray="${(ring.timeRatio * 158.3).toFixed(1)} 163.4" transform="rotate(-90 42 42)"/>
          </svg>
          <div class="ring-center"><div class="p num">${Math.round(ring.rawSpentRatio * 100)}<span style="font-size:10px">%</span></div><div class="l">预算已用</div></div>
        </div>
        <div style="flex:1">
          <div class="h2" style="font-size:16px">${ring.state === 'over' ? '这个月超支了' : ring.state === 'alert' ? '快到头了' : ring.state === 'watch' ? '留意一下' : '还在节奏里'}</div>
          <div class="muted" style="margin-top:4px">时间过了 ${(ring.timeRatio * 100).toFixed(0)}%，钱花了 ${Math.round(ring.rawSpentRatio * 100)}%${ring.state === 'over' ? `，超出 ¥${C.formatCents(-s.month.remaining)}` : ''}</div>
          <div class="muted" style="margin-top:6px;color:var(--text-3)">环内细线 = 时间进度</div>
        </div>
      </div>` : '';

    const inboxBlock = inbox.render ? `
      <div class="inbox-bar" data-act="open-inbox">
        <span class="dot"></span>
        <span class="t">${inbox.items[0].type === 'recurring_due' ? '有一笔周期账单等你确认' : inbox.items[0].type === 'overdue_card' ? '信用卡已过还款日' : '有 1 处同步冲突待选择'}</span>
        <span class="n">${inbox.count}</span>
        <span style="font-size:12px;color:var(--primary)">›</span>
      </div>` : '';

    const recentBlock = recent.length ? `
      <div class="sec-head"><span class="t">最近</span><span class="a" data-act="go-list">查看全部 ›</span></div>
      <div class="txn-rows">${recent.map(txnRow).join('')}</div>` : emptyRecent();

    const mini = s.month.count > 0 ? `
      <div class="mini-grid">
        <div class="mini" data-act="go-report">
          <div class="t">🔥 连续记账</div>
          <div class="v">${streakDays()} <span style="font-size:11px;font-weight:400;color:var(--text-3)">天</span></div>
          <div class="cell-sub">本月 ${s.month.count} 笔</div>
        </div>
        <div class="mini" data-act="go-report">
          <div class="t">本周趋势</div>
          <div class="spark">${weekBars()}</div>
        </div>
      </div>` : '';

    return `
      <div class="topbar">
        <div class="book-switch" data-act="book-menu">${esc(book.name)}<span class="caret"></span></div>
        <div class="row gap8">
          ${U.mode === 'offline' ? '<span class="offline-chip">离线</span>' : ''}
          <button class="icon-btn" data-act="search" aria-label="搜索">⌕</button>
          <button class="icon-btn" data-act="go-settings" aria-label="设置">⚙</button>
        </div>
      </div>
      ${U._bookMenu ? bookMenu() : ''}
      <div class="scroll">
        <div class="pad">${triBlock}${allowBlock}${ringBlock}${inboxBlock}${recentBlock}${mini}</div>
        <div style="height:96px"></div>
      </div>
      ${undoBar()}
      ${U.undo ? '' : `<button class="fab" data-act="new-entry" aria-label="记一笔">
        <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"><path d="M12 5v14M5 12h14"/></svg>
      </button>`}`;
  }

  function bookMenu() {
    return `<div class="book-menu">
      ${S.books.map((b) => `<div class="it ${b.id === U.activeBook ? 'on' : ''}" data-act="switch-book" data-id="${b.id}">${esc(b.name)}<span>${b.id === U.activeBook ? '✓' : ''}</span></div>`).join('')}
      <div class="it add" data-act="add-book">＋ 新建个人账本</div>
      <div class="tertiary" style="padding:8px 12px 6px">R2 起可共享为家庭账本</div>
    </div>`;
  }

  function searchSheet() {
    return `<div class="sheet-wrap"><div class="scrim" data-act="close-sheet"></div>
      <div class="sheet" style="max-height:52%"><div class="grabber"></div>
        <div class="sheet-head"><span class="h1">搜索</span><button class="icon-btn" data-act="close-sheet">×</button></div>
        <div class="sheet-body">
          <input class="fold-input" data-bind="searchDraft" placeholder="金额、备注、标签、分类、账户" style="height:46px;width:100%;font-size:15px" value="${esc(U.searchDraft || '')}" autofocus />
          <div class="tertiary" style="margin-top:10px">搜索只在本机执行，不上传任何关键词。</div>
        </div>
        <div class="sheet-foot"><button class="btn" data-act="apply-search">搜索</button></div>
      </div></div>`;
  }

  function stateText(s) {    return { calm: '正常', watch: '70%', alert: '90%', over: '超支' }[s] || '';
  }

  function emptyRecent() {
    return `<div class="sec-head"><span class="t">最近</span></div>
      <div class="card" style="text-align:center;padding:28px 20px">
        <div style="font-size:28px;opacity:.5">🫧</div>
        <div style="font-size:13px;color:var(--text-2);margin-top:8px">今天还没有账</div>
        <div class="tertiary" style="margin-top:4px">3 秒记一笔，月底就有故事讲</div>
      </div>`;
  }

  function txnRow(t) {
    const c = catOf(t.categoryId);
    const a = accOf(t.accountId);
    const isInc = t.type === 'income';
    const isTransfer = t.type === 'transfer';
    const amt = t.isRefund ? `+${C.formatCents(t.amountCents)}` : (isInc ? `+${C.formatCents(t.amountCents)}` : `−${C.formatCents(t.amountCents)}`);
    const color = isInc ? 'var(--income)' : t.isRefund ? 'var(--primary)' : 'var(--text)';
    return `<div class="txn-row" data-act="detail" data-id="${t.id}">
      <div class="cat-ico" style="background:${c.color}1F;color:${c.color}">${c.icon}</div>
      <div class="txn-mid">
        <div class="txn-title">${esc(t.note || c.name)}${t.status === 'pending' ? ' <span class="pending-dot" title="窗口内，尚未提交"></span>' : ''}</div>
        <div class="txn-meta"><span>${esc(isTransfer ? '转账' : c.name)}</span><span>·</span><span>${esc(a.name)}</span><span>·</span><span>${hhmm(t.occurredAt)}</span>${t.reimburseStatus === 'pending' ? '<span class="tag" style="height:18px;padding:0 5px">待报销</span>' : ''}</div>
      </div>
      <div class="txn-amt" style="color:${color}">${amt}</div>
    </div>`;
  }

  function streakDays() {
    // demo：按「有记账的不同日期」算连续
    const days = new Set(S.transactions.filter((t) => !t.deletedAt).map((t) => C.dayKey(t.occurredAt)));
    let n = 0;
    const d = new Date();
    for (let i = 0; i < 40; i++) {
      const k = C.dayKey(new Date(d.getFullYear(), d.getMonth(), d.getDate() - i));
      if (days.has(k)) n++;
      else if (i > 0) break;
    }
    return n;
  }

  function weekBars() {
    const vals = [];
    for (let i = 6; i >= 0; i--) {
      const d = new Date();
      d.setDate(d.getDate() - i);
      const day = new Date(d.getFullYear(), d.getMonth(), d.getDate());
      const next = new Date(day.getTime() + C.DAY_MS);
      const v = S.transactions
        .filter((t) => !t.deletedAt && t.bookId === U.activeBook && new Date(t.occurredAt) >= day && new Date(t.occurredAt) < next)
        .reduce((sum, t) => sum + C.expenseDelta(t), 0);
      vals.push(Math.max(0, v));
    }
    const max = Math.max(1, ...vals);
    return vals
      .map((v) => `<i style="height:${v === 0 ? 4 : Math.max(8, Math.round((v / max) * 44))}px"></i>`)
      .join('');
  }

  function loadingHome() {
    return `<div class="topbar"><div class="skel" style="width:88px;height:20px"></div><div class="skel" style="width:64px;height:20px"></div></div>
      <div class="pad">
        <div class="skel" style="height:196px;margin-top:8px"></div>
        <div class="skel" style="height:86px;margin-top:12px"></div>
        <div class="skel" style="height:96px;margin-top:12px"></div>
        <div class="skel" style="height:18px;margin-top:24px;width:40%"></div>
        <div class="skel" style="height:64px;margin-top:10px"></div>
        <div class="skel" style="height:64px;margin-top:8px"></div>
      </div>
      <div class="tertiary" style="text-align:center;margin-top:20px">正在打开本地账本…</div>`;
  }

  function errorHome() {
    return `<div class="page-head"><span class="h2">今天</span></div>
      <div class="err-box">
        <div class="t">本地账本读取失败</div>
        <div class="s">可能是存储空间不足或数据库损坏。你的数据仍在设备上，不会上传任何内容。</div>
      </div>
      <div class="pad">
        <button class="btn ghost" data-act="retry" style="margin-bottom:12px">重试</button>
        <button class="btn" data-act="reset" style="background:transparent;border:1px solid var(--border);color:var(--text-2)">从最近快照恢复</button>
      </div>`;
  }

  // ---------------- 记账面板 ----------------
  function entrySheet() {
    const e = U.entry;
    const isTransfer = e.type === 'transfer';
    const inc = e.type === 'income';
    const quick = quickCats();
    const amount = parseAmount(e.amountStr);
    const tpls = S.templates.filter((t) => t.bookId === U.activeBook).sort((a, b) => a.sort - b.sort).slice(0, 5);

    const catGrid = isTransfer ? `
      <div class="kv" style="margin-top:6px">
        <div class="kv-row"><span class="k">从</span><span class="v">${esc(accOf(e.accountId).name)}</span></div>
        <div class="kv-row"><span class="k">到</span><span class="v">${esc(accOf(e.toAccountId).name)}</span></div>
      </div>
      <div class="tpl-strip">${S.accounts.filter((a) => a.bookId === U.activeBook && a.type !== 'credit').map((a) => `<button class="chip ${e.toAccountId === a.id ? 'on' : ''}" data-act="set-to-account" data-id="${a.id}">${esc(a.name)}</button>`).join('')}</div>`
      : `<div class="cat-grid">${quick.all.map((c) => catItem(c, quick.pred.includes(c.id))).join('')}</div>`;

    return `<div class="sheet-wrap">
      <div class="scrim" data-act="close-sheet"></div>
      <div class="sheet">
        <div class="sheet-head">
          <button class="icon-btn" data-act="close-sheet" aria-label="关闭" style="font-size:18px">×</button>
          <div class="seg">
            ${[['expense', '支出'], ['income', '收入'], ['transfer', '转账']].map(([k, l]) => `<button class="${e.type === k ? 'on' : ''}" data-act="set-type" data-type="${k}">${l}</button>`).join('')}
          </div>
          <button class="icon-btn" data-act="save-entry" aria-label="保存" style="color:${amount > 0 ? 'var(--primary)' : 'var(--text-3)'};font-size:17px">✓</button>
        </div>
        <div class="sheet-body">
          <div class="amount-display">
            <span class="c">¥</span>
            <span class="v">${e.amountStr || '0.00'}</span>
            <span class="cursor"></span>
          </div>
          <div class="collapse" style="font-size:10px;color:var(--text-3);text-align:right;padding:0 4px 4px">${esc(bookOf(U.activeBook).name)} · 今天 ${pad2(new Date().getHours())}:${pad2(new Date().getMinutes())}</div>

          ${!isTransfer ? `<div class="tpl-strip">
            ${tpls.map((t) => `<button class="tpl ${e.tplId === t.id ? 'on' : ''}" style="${e.tplId === t.id ? 'background:var(--primary-soft);border-color:transparent' : ''}" data-act="use-template" data-id="${t.id}">
              <span>${esc(t.name)}</span><span class="a">${t.amountCents ? C.formatCents(t.amountCents) : '–'}</span>
            </button>`).join('')}
            <button class="tpl new" data-act="new-template">＋ 模板</button>
          </div>` : ''}

          ${catGrid}

          <div class="fold-row" style="margin-top:10px">
            <button class="chip" data-act="toggle-note">${e.note ? '📝 ' + esc(e.note.slice(0, 6)) : '＋ 备注'}</button>
            <button class="chip" data-act="toggle-account">💳 ${esc(accOf(e.accountId).name)}</button>
          </div>
          ${e.noteOpen ? `<div class="fold-row" style="margin-top:8px"><input class="fold-input" data-bind="entry.note" placeholder="写点什么（可选）" value="${esc(e.note)}" maxlength="200" autofocus /><button class="fold-btn" data-act="toggle-note">收起</button></div>` : ''}
          ${e.pickAccount ? `<div style="display:flex;gap:6px;overflow-x:auto;padding:8px 0 0">${S.accounts.filter((a) => a.bookId === U.activeBook).map((a) => `<button class="chip ${e.accountId === a.id ? 'on' : ''}" data-act="set-account" data-id="${a.id}" data-name="${esc(a.name)}">${esc(a.name)}</button>`).join('')}</div>` : ''}
        </div>
        <div class="keypad">
          ${['1', '2', '3'].map((k) => `<button class="key" data-act="key" data-k="${k}">${k}</button>`).join('')}
          <button class="key util" data-act="key" data-k="back" data-longclear="1">⌫</button>
          ${['4', '5', '6'].map((k) => `<button class="key" data-act="key" data-k="${k}">${k}</button>`).join('')}
          <button class="key save" data-act="save-entry" ${amount <= 0 ? 'disabled' : ''}>保存</button>
          ${['7', '8', '9'].map((k) => `<button class="key" data-act="key" data-k="${k}">${k}</button>`).join('')}
          <button class="key util" data-act="key" data-k=".">.</button>
          <button class="key" data-act="key" data-k="0">0</button>
          <button class="key util" data-act="key" data-k="00">00</button>
        </div>
        <div class="kfoot">
          <span class="tertiary" style="flex:1">${e.tplId ? '模板已带出全部字段 · 点保存即完成' : '分类已预填，可直接保存'}</span>
          ${e.noteOpen ? '' : '<span class="tertiary">长按 ⌫ 清空</span>'}
        </div>
      </div>
    </div>`;
  }

  function catItem(c, isPred) {
    const e = U.entry;
    return `<button class="cat-item ${e.categoryId === c.id ? 'on' : ''}" data-act="set-cat" data-id="${c.id}" style="position:relative">
      <span class="ico" style="background:${c.color}1F;color:${c.color}">${c.icon}</span>
      <span class="nm">${esc(c.name)}</span>
      ${isPred ? '<span class="pred-badge">预测</span>' : ''}
    </button>`;
  }

  function quickCats() {
    const v = U.entry.type === 'income' ? 'income' : 'expense';
    const counts = {};
    S.transactions.filter((t) => t.bookId === U.activeBook && !t.deletedAt).forEach((t) => { counts[t.categoryId] = (counts[t.categoryId] || 0) + 1; });
    const ranked = Object.entries(counts).sort((a, b) => b[1] - a[1]).map(([id]) => id);
    const pool = S.categories.filter((c) => c.direction === v);
    const rec = [];
    for (const id of ranked) {
      const c = pool.find((x) => x.id === id);
      if (c && !rec.includes(id)) rec.push(id);
      if (rec.length >= 6) break;
    }
    for (const c of pool) { if (rec.length >= 6) break; if (!rec.includes(c.id)) rec.push(c.id); }
    const h = new Date().getHours();
    const predPool = h < 10 ? ['c_food', 'c_transport'] : h < 14 ? ['c_food', 'c_shopping'] : h < 18 ? ['c_coffee', 'c_food'] : ['c_food', 'c_fun'];
    const pred = predPool.filter((id) => pool.some((c) => c.id === id) && !rec.includes(id)).slice(0, 2);
    // 预测不足 2 个时，从未出现的分类里补足，保证「6 最近 + 2 预测」的结构始终成立
    if (pred.length < 2) {
      for (const c of pool) {
        if (pred.length >= 2) break;
        if (!rec.includes(c.id) && !pred.includes(c.id)) pred.push(c.id);
      }
    }
    const all = rec.concat(pred).slice(0, 8).map((id) => pool.find((c) => c.id === id)).filter(Boolean);
    // 若不足 8，补默认
    if (all.length < 8) {
      pool.forEach((c) => { if (all.length < 8 && !all.find((x) => x.id === c.id)) all.push(c); });
    }
    return { rec, pred, all };
  }

  function parseAmount(str) {
    if (!str) return 0;
    const n = Number(str);
    if (!isFinite(n)) return 0;
    return Math.round(n * 100);
  }

  // ---------------- 预算 / 额度 sheet ----------------
  function allowanceSheet() {
    const a = C.todayAllowance(S, U.activeBook, new Date());
    const s = C.summarize(S, U.activeBook, new Date());
    if (!a.hasBudget) return budgetSheet('没有预算时，今日可花无从算起');
    return `<div class="sheet-wrap">
      <div class="scrim" data-act="close-sheet"></div>
      <div class="sheet" style="max-height:76%">
        <div class="grabber"></div>
        <div class="sheet-head"><span class="h1">今日可花</span><button class="icon-btn" data-act="close-sheet">×</button></div>
        <div class="sheet-body">
          <div style="text-align:center;padding:8px 0 18px">
            <div style="font-size:40px;font-weight:600;font-family:var(--num);font-variant-numeric:tabular-nums;color:${a.state === 'over' ? 'var(--accent)' : 'var(--text)'}">¥${C.formatCents(Math.max(0, a.remaining))}</div>
            <div class="muted" style="margin-top:6px">预算剩余 ¥${C.formatCents(a.remaining)} ÷ 剩余 ${a.daysLeft} 天</div>
          </div>
          <div class="kv">
            <div class="kv-row"><span class="k">月预算</span><span class="v num">¥${C.formatCents(a.budgetCents)}</span></div>
            <div class="kv-row"><span class="k">本月已花</span><span class="v num">¥${C.formatCents(a.spent)}</span></div>
            <div class="kv-row"><span class="k">预算剩余</span><span class="v num" style="${a.remaining < 0 ? 'color:var(--accent)' : ''}">¥${C.formatCents(a.remaining)}</span></div>
            <div class="kv-row"><span class="k">剩余天数（含今天）</span><span class="v num">${a.daysLeft} 天</span></div>
            <div class="kv-row"><span class="k">今日可花</span><span class="v num">¥${C.formatCents(Math.max(0, a.perDay))}</span></div>
          </div>
          <div class="muted" style="padding:14px 4px 0">口径：月预算剩余 ÷ 本月剩余天数（含今天）。超支时今日可花为 0，不会出现负数。</div>
        </div>
        <div class="sheet-foot">
          ${a.state === 'over' ? '<button class="btn" data-act="new-entry">记一笔</button>' : '<button class="btn ghost" data-act="close-sheet">知道了</button>'}
        </div>
      </div>
    </div>`;
  }

  function budgetSheet(hintText) {
    const b = C.budgetOf(S, U.activeBook, C.monthKey(new Date()));
    return `<div class="sheet-wrap">
      <div class="scrim" data-act="close-sheet"></div>
      <div class="sheet" style="max-height:70%">
        <div class="grabber"></div>
        <div class="sheet-head"><span class="h1">本月预算</span><button class="icon-btn" data-act="close-sheet">×</button></div>
        <div class="sheet-body">
          ${hintText ? `<div class="muted" style="margin-bottom:12px">${esc(hintText)}</div>` : ''}
          <div class="muted" style="margin-bottom:10px">${C.monthKey(new Date())} · 只影响「本月还剩多少」与今日可花</div>
          <div style="display:flex;align-items:baseline;gap:8px;border-bottom:1px solid var(--divider);padding-bottom:10px">
            <span style="font-size:20px;color:var(--text-2)">¥</span>
            <input data-bind="budgetDraft" inputmode="decimal" value="${U.budgetDraft || (b ? (b.amountCents / 100).toString() : '')}" placeholder="4000" style="flex:1;border:0;background:transparent;font-size:32px;font-family:var(--num);color:var(--text);outline:none" />
          </div>
          <div class="row gap8" style="margin-top:14px">
            ${[3000, 4000, 5000, 6000].map((n) => `<button class="chip" data-act="quick-budget" data-n="${n}">¥${n.toLocaleString()}</button>`).join('')}
          </div>
        </div>
        <div class="sheet-foot"><button class="btn" data-act="save-budget">保存预算</button></div>
      </div>
    </div>`;
  }

  // ---------------- 明细列表 ----------------
  function listHTML() {
    if (U.mode === 'loading') return `<div class="page-head"><span class="h2">流水</span></div><div class="pad"><div class="skel" style="height:52px"></div><div class="skel" style="height:52px;margin-top:10px"></div><div class="skel" style="height:52px;margin-top:10px"></div></div>`;
    const v = vState();
    const groups = C.groupByDay(v, U.activeBook, U.filter);
    const monthAgg = C.summarize(v, U.activeBook, new Date());
    const fLabel = filterLabel();

    const rows = groups.map((g) => `
      <div class="sticky-date"><span class="d">${dayLabel(g.date)} · ${weekday(g.date)}</span><span>${[g.expense ? `支出 ¥${C.formatCents(g.expense)}` : '', g.income ? `收入 ¥${C.formatCents(g.income)}` : ''].filter(Boolean).join(' · ') || '转账'}</span></div>
      ${g.items.map((t) => U.selecting ? selectableRow(t) : txnRow(t)).join('')}
    `).join('');

    const empty = groups.length === 0 ? `<div class="empty">
      <div class="creature">🫧</div>
      <div class="t">${U.filter.q ? '没找到这笔' : '这个月还空着'}</div>
      <div class="s">${U.filter.q ? '换个关键词，或清掉筛选条件' : '记下第一笔，时间轴就开始长出来'}</div>
      ${U.filter.q || Object.keys(U.filter).length ? '<button class="btn ghost small" data-act="clear-filter" style="margin-top:14px">清除筛选</button>' : '<button class="btn small" data-act="new-entry" style="margin-top:14px">记一笔</button>'}
    </div>` : '';

    return `<div class="page-head">
      <button class="icon-btn" data-act="back" aria-label="返回">‹</button>
      <div style="text-align:center"><div class="h2">${C.monthKey(new Date()).replace('-', ' 年 ')} 月</div><div class="tertiary">${monthAgg.month.count} 笔 · 净支出 ¥${C.formatCents(monthAgg.month.spent)}</div></div>
      <button class="icon-btn" data-act="toggle-select" style="font-size:13px;color:${U.selecting ? 'var(--primary)' : 'var(--text-2)'}">${U.selecting ? '取消' : '多选'}</button>
    </div>
    <div class="quick-filters">
      <button class="chip ${!U.filter.categoryId && !U.filter.reimburse && !U.filter.tagId ? 'on' : ''}" data-act="filter-all">全部</button>
      <button class="chip ${U.filter.reimburse ? 'on' : ''}" data-act="filter-reimburse">待报销</button>
      ${S.categories.filter((c) => c.direction === 'expense').slice(0, 4).map((c) => `<button class="chip ${U.filter.categoryId === c.id ? 'on' : ''}" data-act="filter-cat" data-id="${c.id}">${c.name}</button>`).join('')}
      <button class="chip" data-act="filter-more">筛选 ⚙</button>
    </div>
    ${fLabel ? `<div class="pad"><div class="row between" style="padding:6px 0 10px"><span class="tertiary">已筛选：${esc(fLabel)}</span><span class="tertiary" data-act="clear-filter" style="color:var(--primary);cursor:pointer">清除</span></div></div>` : ''}
    <div class="scroll" style="flex:1">${rows}${empty}<div style="height:100px"></div></div>
    ${U.selecting ? batchBar() : ''}`;
  }

  function selectableRow(t) {
    const c = catOf(t.categoryId);
    const sel = U.batch.includes(t.id);
    return `<div class="txn-row" data-act="pick" data-id="${t.id}">
      <span class="check ${sel ? 'on' : ''}">${sel ? '✓' : ''}</span>
      <div class="cat-ico" style="background:${c.color}1F;color:${c.color}">${c.icon}</div>
      <div class="txn-mid"><div class="txn-title">${esc(t.note || c.name)}</div><div class="txn-meta">${esc(c.name)} · ${esc(accOf(t.accountId).name)}</div></div>
      <div class="txn-amt">−${C.formatCents(t.amountCents)}</div>
    </div>`;
  }

  function batchBar() {
    return `<div class="batch-bar">
      <div class="n">已选 ${U.batch.length}</div>
      <button class="batch-act" data-act="batch-cat"><span class="i">◧</span>改分类</button>
      <button class="batch-act" data-act="batch-account"><span class="i">▤</span>改账户</button>
      <button class="batch-act" data-act="batch-tag"><span class="i">◇</span>打标签</button>
      <button class="batch-act" data-act="batch-delete"><span class="i">⌫</span>删除</button>
    </div>`;
  }

  function filterLabel() {
    const parts = [];
    if (U.filter.categoryId) parts.push(catOf(U.filter.categoryId).name);
    if (U.filter.reimburse) parts.push('待报销');
    if (U.filter.tagId) parts.push(tagOf(U.filter.tagId).name);
    if (U.filter.q) parts.push(`“${U.filter.q}”`);
    return parts.join(' · ');
  }

  // ---------------- 详情 ----------------
  function detailHTML() {
    const t = S.transactions.find((x) => x.id === U.detailId);
    if (!t) return `<div class="page-head"><button class="icon-btn" data-act="back">‹</button><span class="h2">流水</span><span style="width:44px"></span></div><div class="empty"><div class="creature">🫧</div><div class="t">这笔不在了</div><div class="s">可能已被删除，删掉的账可以恢复</div><button class="btn small" data-act="back" style="margin-top:14px">返回</button></div>`;
    const c = catOf(t.categoryId);
    const a = accOf(t.accountId);
    const isInc = t.type === 'income';
    const refunds = S.transactions.filter((x) => x.parentTxnId === t.id && x.isRefund && !x.deletedAt);
    const refunded = refunds.reduce((s, x) => s + x.amountCents, 0);
    return `<div class="page-head">
      <button class="icon-btn" data-act="back">‹</button>
      <span class="h2">详情</span>
      <button class="icon-btn" data-act="more" style="font-size:18px">⋯</button>
    </div>
    <div class="scroll">
      <div class="detail-hero">
        <div class="amt" style="font-size:${fitPx(t.amountCents, 38)}px;color:${isInc ? 'var(--income)' : 'var(--text)'}">${t.isRefund ? '+' : isInc ? '+' : '−'}¥${C.formatCents(t.amountCents)}</div>
        <div class="cat">${c.icon} ${esc(t.note || c.name)}</div>
        ${t.status === 'pending' ? '<div class="tertiary" style="color:var(--warning);margin-top:6px">窗口内 · 尚未提交</div>' : ''}
      </div>
      <div class="detail-actions">
        <button class="dact" data-act="edit-entry"><span class="i">✎</span>编辑</button>
        <button class="dact" data-act="open-refund"><span class="i">↩</span>退款</button>
        <button class="dact ${(t.tags || []).length ? 'on' : ''}" data-act="open-tag"><span class="i">◇</span>标签 ${(t.tags || []).length || ''}</button>
        <button class="dact ${t.reimburseStatus !== 'none' ? 'on' : ''}" data-act="toggle-reimburse"><span class="i">▥</span>${t.reimburseStatus === 'pending' ? '待报销' : t.reimburseStatus === 'done' ? '已报销' : '报销'}</button>
      </div>
      <div class="pad" style="margin-top:16px">
        <div class="kv">
          <div class="kv-row"><span class="k">分类</span><span class="v">${c.icon} ${esc(c.name)}</span></div>
          <div class="kv-row"><span class="k">账户</span><span class="v">${esc(a.name)}</span></div>
          <div class="kv-row"><span class="k">时间</span><span class="v">${dayLabel(t.occurredAt)} ${hhmm(t.occurredAt)}</span></div>
          <div class="kv-row"><span class="k">账本</span><span class="v">${esc(bookOf(t.bookId).name)}</span></div>
          <div class="kv-row"><span class="k">标签</span><span class="v">${(t.tags || []).length ? t.tags.map((id) => `<span class="tag">${esc(tagOf(id).name)}</span>`).join(' ') : '<span style="color:var(--text-3)">未打标签</span>'}</span></div>
          <div class="kv-row"><span class="k">来源</span><span class="v">${t.isAuto ? '周期自动入账' : t.createdDevice === 'this-device' ? '本机记账' : '其他设备'}</span></div>
          ${t.isAuto ? `<div class="kv-row"><span class="k">可批量撤销</span><span class="v" style="color:var(--primary)">本月自动入账 · 查看</span></div>` : ''}
        </div>
        ${refunded > 0 ? `<div class="card" style="margin-top:12px"><div class="row between"><span class="muted">已退款</span><span class="num" style="color:var(--primary)">−¥${C.formatCents(refunded)}</span></div><div class="tertiary" style="margin-top:6px">退款按发生日冲减，不追溯原月份</div></div>` : ''}
        <div class="card" style="margin-top:12px;border-style:${t.visibility === 'shared' ? 'solid' : 'dashed'}">
          <div class="row between">
            <div><div style="font-size:13px;font-weight:600">这笔是共同的</div><div class="tertiary" style="margin-top:2px">进分账池，家庭账本 R2 启用</div></div>
            <div class="switch ${t.visibility === 'shared' ? 'on' : ''}" data-act="toggle-shared"><i></i></div>
          </div>
        </div>
        <button class="btn ghost" data-act="delete-txn" style="margin-top:16px;color:var(--danger)">删除这笔</button>
        <div class="tertiary" style="text-align:center;margin-top:8px">删除为软删除，可在撤销历史里恢复</div>
      </div>
      <div style="height:40px"></div>
    </div>`;
  }

  // ---------------- 报表 ----------------
  function reportHTML() {
    const r = C.monthReport(vState(), U.activeBook, new Date());
    const s = C.summarize(vState(), U.activeBook, new Date());
    const maxCat = r.categories.length ? r.categories[0].cents : 0;
    return `<div class="page-head"><button class="icon-btn" data-act="back">‹</button><span class="h2">${new Date().getMonth() + 1} 月账单</span><button class="icon-btn" data-act="open-share">↗</button></div>
    <div class="scroll">
      <div class="stat-hero">
        <div class="mon">${r.monthKey} · 共 ${r.count} 笔</div>
        <div class="exp" style="font-size:${fitPx(r.expense, 32)}px">¥${C.formatCents(r.expense)}</div>
        <div class="delta">${r.mom.expensePct == null ? '<span class="tertiary">上月无数据</span>' : `<span style="color:${r.mom.expensePct > 0 ? 'var(--accent)' : 'var(--primary)'}">${r.mom.expensePct > 0 ? '↑' : '↓'} ${Math.abs(r.mom.expensePct * 100).toFixed(0)}%</span><span class="tertiary">较上月</span>`}${r.refundNote ? `<span class="tertiary">· ${esc(r.refundNote.text)}</span>` : ''}</div>
        <div class="split"></div>
        <div class="tri-row">
          <div class="cell"><div class="cell-label">收入</div><div class="cell-val" style="color:var(--income);font-size:18px">¥${C.formatCents(r.income)}</div></div>
          <div class="cell"><div class="cell-label">结余</div><div class="cell-val" style="font-size:18px;color:${r.net < 0 ? 'var(--accent)' : 'var(--text)'}">¥${C.formatCents(r.net)}</div></div>
          <div class="cell"><div class="cell-label">待报销</div><div class="cell-val" style="font-size:18px">¥${C.formatCents(r.reimbursePending)}</div></div>
        </div>
      </div>

      <div class="pad">
        <div class="sec-head"><span class="t">花在哪</span><span class="a" data-act="go-list">看明细 ›</span></div>
        <div class="card">
          ${donutChart(r.categories)}
          <div class="seg-bars" style="margin-top:16px">
            ${r.categories.slice(0, 6).map((c, i) => `<div class="seg-bar-row" data-act="filter-cat" data-id="${c.id}">
              <span class="nm">${esc(c.name)}</span>
              <span class="track"><span class="fill" style="width:${maxCat ? (c.cents / maxCat) * 100 : 0}%;background:${c.color}"></span></span>
              <span class="pct">${(c.pct * 100).toFixed(0)}%</span>
            </div>`).join('') || '<div class="tertiary" style="padding:10px 0">本月还没有支出</div>'}
          </div>
        </div>

        <div class="sec-head"><span class="t">近 30 日趋势</span><span class="a">日均 ¥${C.formatCents(Math.round(r.expense / Math.max(1, new Date().getDate())))}</span></div>
        <div class="card">${trendChart()}<div class="row between" style="margin-top:8px"><span class="tertiary">每日支出</span><span class="tertiary">共 ${r.count} 笔</span></div></div>

        <div class="sec-head"><span class="t">近 7 天</span><span class="a">累计</span></div>
        <div class="card"><div class="spark" style="height:64px">${weekBars()}</div><div class="row between" style="margin-top:8px"><span class="tertiary">柱状对比</span><span class="tertiary">均值 ¥${C.formatCents(Math.round(r.expense / Math.max(1, new Date().getDate())))}/天</span></div></div>

        <div class="sec-head"><span class="t">标签交叉</span><span class="a" data-act="open-tag">管理标签 ›</span></div>
        <div class="card">
          ${tagMatrixHTML()}
        </div>

        <div class="card" style="margin-top:16px;border-style:dashed">
          <div class="row between">
            <div><div style="font-size:14px;font-weight:600">做一张能发朋友圈的账单</div><div class="tertiary" style="margin-top:3px">默认只显示比例与趋势，不带金额和账户名</div></div>
            <button class="btn small" data-act="open-share">生成</button>
          </div>
        </div>
        <div class="tertiary" style="text-align:center;margin:16px 0 8px">Web 端可导出 PDF / CSV，手机端只读展示</div>
      </div>
      <div style="height:40px"></div>
    </div>`;
  }

  function donutChart(cats) {
    if (!cats.length) return '<div class="tertiary" style="padding:8px 0">本月还没有支出，占比环暂不显示。</div>';
    const total = cats.reduce((s, c) => s + Math.max(0, c.cents), 0) || 1;
    const R = 54, CIRC = 2 * Math.PI * R;
    let offset = 0;
    const arcs = cats.slice(0, 6).map((c) => {
      const frac = Math.max(0, c.cents) / total;
      const len = frac * CIRC;
      const seg = `<circle cx="60" cy="60" r="${R}" fill="none" stroke="${c.color}" stroke-width="14"
        stroke-dasharray="${len.toFixed(1)} ${(CIRC - len).toFixed(1)}" stroke-dashoffset="${(-offset).toFixed(1)}" stroke-linecap="butt"/>`;
      offset += len;
      return seg;
    }).join('');
    return `<div class="donut-wrap">
      <svg width="120" height="120" viewBox="0 0 120 120">${arcs}</svg>
      <div class="donut-center"><div class="num" style="font-size:18px;font-weight:600">${cats.length}</div><div class="tertiary">分类</div></div>
    </div>
    <div class="donut-legend">
      ${cats.slice(0, 6).map((c) => `<div class="legend-row">
        <span class="dot" style="background:${c.color}"></span>
        <span class="nm">${esc(c.name)}</span>
        <span class="pct">${(c.pct * 100).toFixed(0)}%</span>
      </div>`).join('')}
    </div>`;
  }

  function trendChart() {
    const days = [];
    for (let i = 29; i >= 0; i--) {
      const d = new Date();
      d.setDate(d.getDate() - i);
      const day = new Date(d.getFullYear(), d.getMonth(), d.getDate());
      const next = new Date(day.getTime() + C.DAY_MS);
      const v = S.transactions
        .filter((t) => !t.deletedAt && t.bookId === U.activeBook && new Date(t.occurredAt) >= day && new Date(t.occurredAt) < next)
        .reduce((sum, t) => sum + C.expenseDelta(t), 0);
      days.push(Math.max(0, v));
    }
    const max = Math.max(1, ...days);
    const W = 320, H = 80, pad = 6;
    const x = (i) => pad + (i * (W - pad * 2)) / (days.length - 1);
    const y = (v) => H - pad - (v / max) * (H - pad * 2);
    const pts = days.map((v, i) => `${x(i).toFixed(1)},${y(v).toFixed(1)}`).join(' ');
    const area = `${pad},${H - pad} ${pts} ${W - pad},${H - pad}`;
    const last = days[days.length - 1];
    const label = new Date().getDate();
    return `<svg class="trend-svg" viewBox="0 0 ${W} ${H}" preserveAspectRatio="none">
      <polygon points="${area}" fill="var(--primary-soft)" opacity=".7"/>
      <polyline points="${pts}" fill="none" stroke="var(--primary)" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/>
      <circle cx="${x(days.length - 1)}" cy="${y(last)}" r="3.5" fill="var(--primary)"/>
    </svg>
    <div class="row between" style="margin-top:6px"><span class="tertiary">近 30 日 · 今日 ¥${C.formatCents(last)}</span><span class="tertiary">${label} 号</span></div>`;
  }

  function tagMatrixHTML() {
    const m = C.tagMatrix(S, U.activeBook, [C.monthKey(new Date())], new Date());
    if (!m.tags.length) return '<div class="tertiary" style="padding:8px 0">还没有带标签的支出。在交易详情里打标签，这里就会长出交叉表。</div>';
    return `<div class="row between" style="font-size:11px;color:var(--text-3);padding-bottom:6px"><span>标签</span><span>本月</span></div>
      ${m.tags.slice(0, 5).map((t) => `<div class="row between" style="padding:8px 0;border-top:1px solid var(--divider)">
        <span class="tag" style="background:${t.color}1F;color:${t.color}">${esc(t.name)}</span>
        <span class="num" style="font-size:13px">¥${C.formatCents(t.total)}</span>
      </div>`).join('')}`;
  }

  // ---------------- 分享卡后台 ----------------
  function shareSheet() {
    const r = C.monthReport(S, U.activeBook, new Date());
    const total = r.expense || 1;
    const v = U.share.variant;
    const dark = v >= 3;
    const accent = dark ? '#2E9B80' : '#1F6F5C';
    return `<div class="sheet-wrap">
      <div class="scrim" data-act="close-sheet"></div>
      <div class="sheet" style="max-height:92%">
        <div class="grabber"></div>
        <div class="sheet-head"><span class="h1">${new Date().getMonth() + 1} 月账单</span><button class="icon-btn" data-act="close-sheet">×</button></div>
        <div class="sheet-body">
          <div class="share-card ${dark ? 'dark' : ''}" id="share-card">
            <div class="sc-top"><span>LEDGER · ${new Date().getFullYear()}.${String(new Date().getMonth() + 1).padStart(2, "0")}</span><span>月报</span></div>
            <div>
              <div class="sc-big">这个月，我把钱花在</div>
              <div class="sc-num ${U.share.showAmount ? '' : 'mask'}" style="font-size:${fitPx(r.expense, 40)}px">${U.share.showAmount ? '¥' + C.formatCents(r.expense) : '¥ ••••'}</div>
              <div style="font-size:10px;opacity:.55;margin-top:4px">${U.share.showAmount ? `${r.count} 笔 · 收入 ¥${C.formatCents(r.income)}` : `${r.count} 笔 · 金额已隐藏`}</div>
              <div style="display:flex;gap:14px;font-size:10px;opacity:.55;margin-top:10px">
                ${U.share.showAmount
                  ? `<span>日均 ¥${C.formatCents(Math.round(r.expense / Math.max(1, new Date().getDate())))}</span><span>最大一笔 ¥${C.formatCents(r.categories[0] ? r.categories[0].cents : 0)}</span>`
                  : `<span>${r.categories.length} 个分类</span><span>记账 ${streakDays()} 天</span><span>日均占比已隐藏</span>`}
              </div>
              <div class="sc-cats" style="margin-top:18px">
                ${r.categories.slice(0, 4).map((c) => `<div class="sc-cat">
                  <span style="width:44px">${esc(c.name)}</span>
                  <span class="bar2"><i style="width:${(c.pct * 100).toFixed(0)}%;background:${dark ? c.color : c.color}"></i></span>
                  <span style="width:28px;text-align:right;font-family:var(--num)">${(c.pct * 100).toFixed(0)}%</span>
                </div>`).join('')}
              </div>
            </div>
            <div class="sc-foot"><span>记账第 ${streakDays()} 天</span><span style="color:${accent};opacity:1">Ledger</span></div>
            <div class="sc-creature">🐚</div>
          </div>

          <div class="row between" style="margin-top:16px">
            <div><div style="font-size:13px;font-weight:600">显示金额</div><div class="tertiary">默认关闭，关闭时只显示比例与趋势</div></div>
            <div class="switch ${U.share.showAmount ? 'on' : ''}" data-act="toggle-share-amount"><i></i></div>
          </div>
          <div class="tertiary" style="margin-top:10px">家庭账本卡片默认隐去对方明细；账户名永不出现在卡片上。</div>
          <div class="sec-head" style="margin-top:14px"><span class="t">模板（深浅各 3）</span></div>
          <div class="tpl-picker">
            ${[0, 1, 2, 3, 4, 5].map((i) => {
              const d = i >= 3;
              const bgs = d ? ['#101A17', '#121212', '#141A20'] : ['#FAF6EF', '#FFFFFF', '#F3EEE4'];
              return `<div class="tpl-thumb ${U.share.variant === i ? 'on' : ''}" data-act="share-variant" data-i="${i}">
                <div class="a" style="background:${bgs[i % 3]}"></div>
                <div style="position:absolute;left:6px;bottom:5px;width:12px;height:3px;border-radius:2px;background:${d ? '#2E9B80' : '#1F6F5C'}"></div>
              </div>`;
            }).join('')}
          </div>
        </div>
        <div class="sheet-foot"><button class="btn" data-act="share-out">保存到相册 / 分享</button></div>
      </div>
    </div>`;
  }

  // ---------------- 退款 / 标签 sheet ----------------
  function refundSheet() {
    const t = S.transactions.find((x) => x.id === U.detailId);
    if (!t) return '';
    return `<div class="sheet-wrap"><div class="scrim" data-act="close-sheet"></div>
      <div class="sheet" style="max-height:64%"><div class="grabber"></div>
        <div class="sheet-head"><span class="h1">退款</span><button class="icon-btn" data-act="close-sheet">×</button></div>
        <div class="sheet-body">
          <div class="muted" style="margin-bottom:10px">原单：${esc(t.note || catOf(t.categoryId).name)} · ¥${C.formatCents(t.amountCents)}</div>
          <div style="display:flex;align-items:baseline;gap:8px;border-bottom:1px solid var(--divider);padding-bottom:10px">
            <span style="font-size:20px;color:var(--text-2)">¥</span>
            <input data-bind="refundDraft" inputmode="decimal" placeholder="0.00" style="flex:1;border:0;background:transparent;font-size:32px;font-family:var(--num);color:var(--text);outline:none" />
          </div>
          <div class="muted" style="margin-top:12px">按发生日冲减原单分类，不产生收入；本月剩余会增加。支持分多次退。</div>
        </div>
        <div class="sheet-foot"><button class="btn" data-act="save-refund">确认退款</button></div>
      </div></div>`;
  }

  function tagSheet() {
    const t = S.transactions.find((x) => x.id === U.detailId);
    if (!t) return '';
    return `<div class="sheet-wrap"><div class="scrim" data-act="close-sheet"></div>
      <div class="sheet" style="max-height:66%"><div class="grabber"></div>
        <div class="sheet-head"><span class="h1">标签</span><button class="icon-btn" data-act="close-sheet">×</button></div>
        <div class="sheet-body">
          <div style="display:flex;gap:8px;flex-wrap:wrap">
            ${S.tags.map((tg) => `<button class="chip ${(t.tags || []).includes(tg.id) ? 'on' : ''}" data-act="toggle-tag" data-id="${tg.id}"><span style="width:7px;height:7px;border-radius:50%;background:${tg.color}"></span>${esc(tg.name)}</button>`).join('')}
          </div>
          <div class="fold-row" style="margin-top:14px">
            <input class="fold-input" data-bind="tagDraft" placeholder="新建标签" maxlength="12" />
            <button class="fold-btn" data-act="add-tag">创建</button>
          </div>
          <div class="tertiary" style="margin-top:12px">标签不强制、不阻塞任何流程。也可以批量打标签。</div>
        </div>
      </div></div>`;
  }

  // ---------------- 待处理 ----------------
  function inboxHTML() {
    const inbox = C.inboxItems(S, U.activeBook, new Date());
    const groups = inbox.groups;
    return `<div class="page-head"><button class="icon-btn" data-act="back">‹</button><span class="h2">待处理</span><span class="tertiary" style="width:44px;text-align:right">${inbox.count} 项</span></div>
    <div class="scroll">
      <div class="pad" style="padding-top:6px">
        <div class="muted" style="margin-bottom:14px">逐条处理。这里不提供「全部忽略」—— 那等于静默覆盖。</div>
        ${groups.map((g) => `
          <div class="sec-head" style="margin-top:8px"><span class="t">${g.label} · ${g.items.length}</span></div>
          ${g.items.map((it) => inboxItem(it)).join('')}
        `).join('')}
        ${groups.length === 0 ? `<div class="empty"><div class="creature">✅</div><div class="t">都处理完了</div><div class="s">收件区空时，首页那条入口会自动消失</div></div>` : ''}
      </div>
      <div style="height:60px"></div>
    </div>`;
  }

  function inboxItem(it) {
    if (it.type === 'recurring_due') {
      const r = S.recurring.find((x) => x.id === it.refId);
      return `<div class="inbox-item">
        <div class="inbox-type">周期账单 · 明天到期</div>
        <div class="inbox-title">${esc(r ? r.name : it.payload.name)}</div>
        <div class="inbox-note">金额已填 ¥${C.formatCents(it.payload.amountCents || (r ? r.amountCents : 0))}，可变金额可在确认时改数</div>
        <div class="inbox-op">
          <button class="btn small ghost" data-act="recurring-skip" data-id="${it.id}">跳过本期</button>
          <button class="btn small" data-act="recurring-confirm" data-id="${it.id}">确认入账</button>
        </div>
      </div>`;
    }
    if (it.type === 'overdue_card') {
      return `<div class="inbox-item">
        <div class="inbox-type">逾期未还</div>
        <div class="inbox-title">${esc(it.payload.name)} 本期应还 ¥${C.formatCents(it.payload.dueCents)}</div>
        <div class="inbox-note">还款日 ${it.payload.dueDay} 号 · 已逾期。记一笔「还款」会同时减少欠款与可用余额</div>
        <div class="inbox-op">
          <button class="btn small ghost" data-act="inbox-later" data-id="${it.id}">稍后</button>
          <button class="btn small" data-act="card-repay" data-id="${it.id}">去还款</button>
        </div>
      </div>`;
    }
    if (it.type === 'conflict') {
      return `<div class="inbox-item">
        <div class="inbox-type">同步冲突</div>
        <div class="inbox-title">同一笔有两个版本</div>
        <div class="inbox-note">${esc(it.payload.note)}</div>
        <div class="conflict-box">
          <div class="conflict-side" data-act="resolve" data-side="local"><div style="opacity:.6">本机 · 12:04</div><b>¥168.00</b><div class="src">来自 iPhone 15</div></div>
          <div class="conflict-side" data-act="resolve" data-side="remote"><div style="opacity:.6">iPad · 12:07</div><b>¥186.00</b><div class="src">来自 iPad Air</div></div>
        </div>
        <div class="tertiary" style="margin-top:8px">不做推荐、不默认选中，由你决定</div>
      </div>`;
    }
    return `<div class="inbox-item"><div class="inbox-type">草稿</div><div class="inbox-title">${esc(it.payload.title || '一条待确认草稿')}</div><div class="inbox-op"><button class="btn small ghost" data-act="inbox-later">忽略本条</button><button class="btn small">确认</button></div></div>`;
  }

  // ---------------- 状态栏 / 侧栏 ----------------
  function updateSide() {
    const s = C.summarize(S, U.activeBook, new Date());
    const el = (id) => document.getElementById(id);
    if (el('kpi-today')) el('kpi-today').textContent = '¥' + C.formatCents(s.today.net);
    if (el('kpi-caliber')) el('kpi-caliber').textContent = s.month.label + ' ¥' + C.formatCents(s.month.remaining);
    if (el('kpi-available')) el('kpi-available').textContent = '¥' + C.formatCents(s.available.cents);
    if (el('kpi-queue')) el('kpi-queue').textContent = String(S.syncQueue.length + S.transactions.filter((t) => t.status === 'pending').length);
    if (el('netchip')) el('netchip').innerHTML = U.mode === 'offline' ? '<span class="offline-chip">离线</span>' : '';
    if (el('clock')) el('clock').textContent = `${new Date().getHours()}:${pad2(new Date().getMinutes())}`;
    const note = el('mode-note');
    if (note) note.textContent = {
      normal: '种子数据：2026-12，月预算 4,000。',
      empty: '零预算、零流水：三主数字仍完整可见，显示 0.00 与「还没花」。',
      loading: '首屏骨架屏，目标 ≤ 800ms。',
      error: '本地库读取失败的兜底，提供重试与快照恢复。',
      overflow: '注入 ¥9,999,999.99、200 字备注、20 个标签。',
      offline: '离线：全部功能可用，底部出现待补传。',
      pending: '一笔交易处于 10 秒窗口内，数字已计入。',
    }[U.mode] || '';
  }

  // ---------------- 渲染 ----------------
  function render() {
    const app = document.getElementById('app');
    if (!app) return;
    const sc = app.querySelector('.scroll');
    if (sc) U.scroll[U.page] = sc.scrollTop;

    let body = '';
    if (U.page === 'home') body = homeHTML();
    else if (U.page === 'list') body = listHTML();
    else if (U.page === 'detail') body = detailHTML();
    else if (U.page === 'report') body = reportHTML();
    else if (U.page === 'inbox') body = inboxHTML();
    else if (U.page === 'me') body = meHTML();

    let sheet = '';
    if (U.sheet === 'entry') sheet = entrySheet();
    else if (U.sheet === 'allowance') sheet = allowanceSheet();
    else if (U.sheet === 'budget') sheet = budgetSheet();
    else if (U.sheet === 'share') sheet = shareSheet();
    else if (U.sheet === 'refund') sheet = refundSheet();
    else if (U.sheet === 'tag') sheet = tagSheet();
    else if (U.sheet === 'search') sheet = searchSheet();

    const toastHTML = U.toast ? `<div class="toast">${esc(U.toast)}</div>` : '';
    app.innerHTML = body + sheet + toastHTML + tabBar();

    document.documentElement.setAttribute('data-theme', U.theme);
    if (sc) {
      const ns = app.querySelector('.scroll');
      if (ns) ns.scrollTop = U.scroll[U.page] || 0;
    }
    animateNumbers();
    updateSide();
  }

  // ---------------- 动作 ----------------
  function saveEntry() {
    const e = U.entry;
    const cents = parseAmount(e.amountStr);
    if (cents <= 0) { toast('先输入金额'); return; }
    if (e.type === 'transfer' && e.accountId === e.toAccountId) { toast('转出和转入不能是同一个账户'); return; }

    const note = (e.note || '').trim();
    const c = catOf(e.categoryId);
    const label = `${e.type === 'transfer' ? '转账' : c.name} ${C.formatCents(cents)}${U.editingId ? '（已修改）' : ''}`;
    pushHistory(label);

    if (U.editingId) {
      const t = S.transactions.find((x) => x.id === U.editingId);
      if (t) {
        Object.assign(t, {
          amountCents: cents, categoryId: e.categoryId, accountId: e.accountId,
          toAccountId: e.type === 'transfer' ? e.toAccountId : null,
          type: e.type, note, updatedAt: new Date().toISOString(), version: (t.version || 1) + 1, status: 'pending', createdAt: new Date().toISOString(),
        });
      }
      U.editingId = null;
      U.sheet = null;
      S.settings.lastAccount = e.accountId;
      S.settings.lastCategory = e.categoryId;
      persist(); render(); toast('已保存修改');
      return;
    }

    const t = {
      id: uid('t_'), clientId: uid('c_'), bookId: U.activeBook, type: e.type,
      amountCents: cents, accountId: e.accountId, toAccountId: e.type === 'transfer' ? e.toAccountId : null,
      categoryId: e.type === 'transfer' ? null : e.categoryId,
      occurredAt: new Date().toISOString(), createdAt: new Date().toISOString(),
      note, tags: [], status: 'pending', isRefund: false, reimburseStatus: 'none',
      deletedAt: null, visibility: 'private', createdDevice: 'this-device',
      version: 1, updatedAt: new Date().toISOString(),
    };
    S.transactions.push(t);
    U.undo = { txnId: t.id, label: `已记 ${label}`, startedAt: Date.now(), canRecat: e.type !== 'transfer', kind: 'create' };
    U.undoPicker = false;
    U.sheet = null;
    S.settings.lastAccount = e.accountId;
    S.settings.lastCategory = e.categoryId;
    persist();
    render();
    startTicker();
  }

  function startTicker() {
    if (U.ticker) return;
    U.ticker = setInterval(() => {
      if (!U.undo) { clearInterval(U.ticker); U.ticker = null; return; }
      const left = C.RULES.UNDO_WINDOW_MS - (Date.now() - U.undo.startedAt);
      const bar = document.getElementById('undo-bar');
      if (bar) {
        const p = bar.querySelector('.prog');
        if (p) p.style.width = Math.max(0, (left / C.RULES.UNDO_WINDOW_MS) * 100) + '%';
      }
      if (left <= 0) commitUndo();
    }, 80);
  }

  function commitUndo() {
    if (!U.undo) return;
    const id = U.undo.txnId;
    const t = S.transactions.find((x) => x.id === id);
    if (t && t.status === 'pending') {
      t.status = 'posted';
      S.syncQueue.push({ id: uid('q_'), entity: 'transactions', entityId: t.id, op: 'upsert', enqueuedAt: new Date().toISOString() });
    }
    U.undo = null;
    U.undoPicker = false;
    if (U.ticker) { clearInterval(U.ticker); U.ticker = null; }
    persist();
    render();
    toast(U.mode === 'offline' ? '已保存到本地，联网后补传' : '已保存');
  }

  function undoNow() {
    if (!U.undo) return;
    const id = U.undo.txnId;
    const idx = S.transactions.findIndex((x) => x.id === id);
    if (idx >= 0 && S.transactions[idx].status === 'pending') {
      S.transactions.splice(idx, 1); // 服务端从未知道这笔
    }
    U.undo = null;
    U.undoPicker = false;
    if (U.ticker) { clearInterval(U.ticker); U.ticker = null; }
    persist();
    render();
    toast('已撤销，数字已回退');
  }

  // 撤销历史（最多 20 个操作单元）
  U.history = [];
  function pushHistory(label) {
    U.history.unshift({ label, snap: JSON.stringify(S.transactions), at: Date.now() });
    U.history = U.history.slice(0, 20);
  }
  function undoLast() {
    const h = U.history.shift();
    if (!h) { toast('没有可撤销的操作'); return; }
    S.transactions = JSON.parse(h.snap);
    U.sheet = null;
    persist();
    render();
    toast(`已撤销：${h.label}`);
  }

  function deleteTxn(id) {
    const t = S.transactions.find((x) => x.id === id);
    if (!t) return;
    pushHistory(`删除 ${t.note || catOf(t.categoryId).name}`);
    t.deletedAt = new Date().toISOString();
    t.version = (t.version || 1) + 1;
    persist();
    U.page = 'list';
    render();
    toast('已删除，可在撤销历史恢复', 2600);
  }

  function saveRefund() {
    const t = S.transactions.find((x) => x.id === U.detailId);
    const cents = parseAmount(U.refundDraft);
    if (!t || cents <= 0) { toast('输入退款金额'); return; }
    const already = S.transactions.filter((x) => x.parentTxnId === t.id && x.isRefund && !x.deletedAt).reduce((s, x) => s + x.amountCents, 0);
    if (already + cents > t.amountCents) { toast('退款总额不能超过原单金额'); return; }
    pushHistory(`退款 ${C.formatCents(cents)}`);
    const r = {
      id: uid('t_'), clientId: uid('c_'), bookId: t.bookId, type: 'expense', amountCents: cents,
      accountId: t.accountId, categoryId: t.categoryId, occurredAt: new Date().toISOString(),
      createdAt: new Date().toISOString(), note: `退款 · ${t.note || catOf(t.categoryId).name}`,
      tags: [], status: 'pending', isRefund: true, parentTxnId: t.id, reimburseStatus: 'none',
      deletedAt: null, visibility: 'private', createdDevice: 'this-device', version: 1,
    };
    S.transactions.push(r);
    U.undo = { txnId: r.id, label: `已退款 ${C.formatCents(cents)}`, startedAt: Date.now(), canRecat: false, kind: 'refund' };
    U.refundDraft = '';
    U.sheet = null;
    persist();
    render();
    startTicker();
  }

  function batchApply(kind) {
    if (!U.batch.length) { toast('先选几笔'); return; }
    pushHistory(`批量${kind} ${U.batch.length} 笔`);
    const ids = new Set(U.batch);
    if (kind === 'delete') {
      S.transactions.forEach((t) => { if (ids.has(t.id)) { t.deletedAt = new Date().toISOString(); t.version = (t.version || 1) + 1; } });
      U.batch = []; U.selecting = false;
      persist(); render(); toast('已删除，可撤销');
      return;
    }
    if (kind === 'tag') {
      const tagId = 't_work';
      S.transactions.forEach((t) => { if (ids.has(t.id)) t.tags = Array.from(new Set([...(t.tags || []), tagId])); });
      U.batch = []; U.selecting = false;
      persist(); render(); toast('已打标签「出差」');
      return;
    }
    if (kind === 'cat') {
      const cat = 'c_food';
      S.transactions.forEach((t) => { if (ids.has(t.id) && t.type === 'expense') t.categoryId = cat; });
      U.batch = []; U.selecting = false;
      persist(); render(); toast('已改分类为「餐饮」');
      return;
    }
    if (kind === 'account') {
      S.transactions.forEach((t) => { if (ids.has(t.id)) t.accountId = 'a_alipay'; });
      U.batch = []; U.selecting = false;
      persist(); render(); toast('已改账户为「支付宝」');
    }
  }

  function confirmRecurring(itemId) {
    const it = S.pendingItems.find((x) => x.id === itemId);
    const r = S.recurring.find((x) => x.id === it.refId);
    if (!r) return;
    pushHistory(`周期账单 ${r.name}`);
    const t = {
      id: uid('t_'), clientId: uid('c_'), bookId: it.bookId, type: 'expense',
      amountCents: it.payload.amountCents || r.amountCents, accountId: r.accountId || 'a_alipay',
      categoryId: r.categoryId || 'c_fun', occurredAt: new Date().toISOString(), createdAt: new Date().toISOString(),
      note: r.name, tags: [], status: 'pending', isRefund: false, reimburseStatus: 'none',
      deletedAt: null, visibility: 'private', createdDevice: 'this-device', version: 1,
    };
    S.transactions.push(t);
    it.status = 'resolved';
    it.resolvedAt = new Date().toISOString();
    U.undo = { txnId: t.id, label: `已入账 ${r.name}`, startedAt: Date.now(), canRecat: true, kind: 'recurring' };
    persist(); render(); startTicker();
    toast('已入账（确认前不计入任何统计）');
  }

  function resolveConflict(side) {
    const it = S.pendingItems.find((x) => x.type === 'conflict' && x.status === 'open');
    if (!it) return;
    pushHistory('解决冲突');
    it.status = 'resolved';
    it.resolvedAt = new Date().toISOString();
    persist(); render();
    toast(side === 'local' ? '已保留本机版本' : '已采用 iPad 版本');
  }

  // ---------------- 事件 ----------------
  document.addEventListener('click', function (e) {
    const el = e.target.closest('[data-act]');
    if (!el) return;
    const act = el.dataset.act;
    const id = el.dataset.id;

    switch (act) {
      case 'new-entry':
        U.entry = blankEntry(); U.sheet = 'entry'; U.editingId = null; render(); return;
      case 'close-sheet':
        U.sheet = null; U.editingId = null; U.undoPicker = false; render(); return;
      case 'set-type':
        U.entry.type = el.dataset.type;
        if (U.entry.type === 'income') U.entry.categoryId = 'c_salary';
        if (U.entry.type === 'expense') U.entry.categoryId = S.settings.lastCategory || 'c_food';
        render(); return;
      case 'set-cat': U.entry.categoryId = id; U.entry.tplId = null; render(); return;
      case 'set-account':
        U.entry.accountId = id; U.entry.pickAccount = false; render(); return;
      case 'set-to-account': U.entry.toAccountId = id; render(); return;
      case 'toggle-account': U.entry.pickAccount = !U.entry.pickAccount; render(); return;
      case 'toggle-note':
        U.entry.noteOpen = !U.entry.noteOpen; render();
        setTimeout(() => { const i = document.querySelector('[data-bind="entry.note"]'); if (i) i.focus(); }, 30);
        return;
      case 'key': {
        const k = el.dataset.k;
        if (k === 'back') {
          if (e.detail === 0) return;
          U.entry.amountStr = U.entry.amountStr.slice(0, -1);
          render(); return;
        }
        if (k === '.') { if (!U.entry.amountStr.includes('.')) U.entry.amountStr = (U.entry.amountStr || '0') + '.'; render(); return; }
        if (k === '00') { U.entry.amountStr = (U.entry.amountStr || '0') + '00'; }
        else {
          const dot = U.entry.amountStr.indexOf('.');
          if (dot >= 0 && U.entry.amountStr.length - dot > 2) return;
          U.entry.amountStr = (U.entry.amountStr === '0' ? '' : U.entry.amountStr) + k;
          if (U.entry.amountStr.replace('.', '').length > 11) return;
        }
        render(); return;
      }
      case 'save-entry': saveEntry(); return;
      case 'use-template': {
        const t = S.templates.find((x) => x.id === id);
        if (!t) return;
        U.entry.tplId = t.id;
        U.entry.type = 'expense';
        U.entry.categoryId = t.categoryId;
        U.entry.accountId = t.accountId;
        U.entry.note = t.note || '';
        if (t.amountCents) U.entry.amountStr = (t.amountCents / 100).toFixed(2).replace(/\.00$/, '');
        render(); return;
      }
      case 'new-template': toast('M2 支持长按编辑模板排序'); return;
      case 'open-allowance': U.sheet = 'allowance'; render(); return;
      case 'open-budget': U.sheet = 'budget'; U.budgetDraft = ''; render(); return;
      case 'quick-budget': U.budgetDraft = el.dataset.n; render(); return;
      case 'save-budget': {
        const cents = parseAmount(U.budgetDraft);
        if (cents <= 0) { toast('输入一个预算数字'); return; }
        const key = C.monthKey(new Date());
        const ex = C.budgetOf(S, U.activeBook, key);
        if (ex) ex.amountCents = cents;
        else S.budgets.push({ id: uid('bud_'), bookId: U.activeBook, scope: 'total', periodKey: key, amountCents: cents, deletedAt: null });
        U.sheet = null; persist(); render(); toast('预算已设好，今日可花已更新');
        return;
      }
      case 'book-menu': {
        const on = !U._bookMenu;
        U._bookMenu = on; render(); return;
      }
      case 'switch-book': U.activeBook = id; S.settings.activeBook = id; U._bookMenu = false; persist(); render(); return;
      case 'back':
        if (U.page === 'detail') { U.page = 'list'; U.detailId = null; }
        else { U.page = 'home'; U.selecting = false; U.batch = []; U._bookMenu = false; }
        render(); return;
      case 'go-list': U.page = 'list'; U.filter = {}; render(); return;
      case 'go-report': U.page = 'report'; render(); return;
      case 'go-home': U.page = 'home'; U.selecting = false; U.batch = []; render(); return;
      case 'go-me': U.page = 'me'; render(); return;
      case 'go-settings': U.page = 'me'; render(); return;
      case 'search': U.sheet = 'search'; U.searchDraft = ''; render(); return;
      case 'apply-search': {
        const q = (U.searchDraft || '').trim();
        U.filter = q ? { q } : {};
        U.sheet = null; U.page = 'list'; render(); return;
      }
      case 'add-book': {
        const nb = { id: uid('b_'), name: `新账本 ${S.books.length + 1}`, type: 'personal', currency: 'CNY', ownerId: 'device-local' };
        S.books.push(nb);
        U.activeBook = nb.id; S.settings.activeBook = nb.id; U._bookMenu = false;
        persist(); render(); toast('已新建个人账本（MVP 不可共享）');
        return;
      }
      case 'detail': U.detailId = id; U.page = 'detail'; U.stack.push('list'); render(); return;
      case 'open-inbox': U.page = 'inbox'; render(); return;
      case 'open-refund': U.sheet = 'refund'; U.refundDraft = ''; render(); return;
      case 'open-tag': U.sheet = 'tag'; render(); return;
      case 'open-share': U.sheet = 'share'; render(); return;
      case 'share-variant': U.share.variant = Number(el.dataset.i); render(); return;
      case 'toggle-share-amount': U.share.showAmount = !U.share.showAmount; render(); return;
      case 'share-out': toast('图片已生成（M2 接入系统分享面板）'); return;
      case 'toggle-reimburse': {
        const t = S.transactions.find((x) => x.id === U.detailId);
        if (!t) return;
        pushHistory('报销标记');
        t.reimburseStatus = t.reimburseStatus === 'none' ? 'pending' : t.reimburseStatus === 'pending' ? 'done' : 'none';
        persist(); render(); return;
      }
      case 'toggle-shared': {
        const t = S.transactions.find((x) => x.id === U.detailId);
        if (!t) return;
        pushHistory('共同开销');
        t.visibility = t.visibility === 'shared' ? 'private' : 'shared';
        persist(); render(); return;
      }
      case 'delete-txn': deleteTxn(U.detailId); return;
      case 'edit-entry': {
        const t = S.transactions.find((x) => x.id === U.detailId);
        if (!t) return;
        U.entry = { type: t.type, amountStr: (t.amountCents / 100).toFixed(2).replace(/\.00$/, ''), categoryId: t.categoryId, accountId: t.accountId, toAccountId: t.toAccountId || 'a_debit', note: t.note, noteOpen: !!t.note, tplId: null, pickAccount: false };
        U.editingId = t.id;
        U.sheet = 'entry';
        render(); return;
      }
      case 'more': toast('更多：复制、导出、报销台账在 M2'); return;
      case 'toggle-select': U.selecting = !U.selecting; U.batch = []; render(); return;
      case 'pick': {
        if (!U.selecting) { U.detailId = id; U.page = 'detail'; }
        else {
          const i = U.batch.indexOf(id);
          if (i >= 0) U.batch.splice(i, 1); else U.batch.push(id);
        }
        render(); return;
      }
      case 'batch-cat': batchApply('cat'); return;
      case 'batch-account': batchApply('account'); return;
      case 'batch-tag': batchApply('tag'); return;
      case 'batch-delete': batchApply('delete'); return;
      case 'filter-all': U.filter = {}; render(); return;
      case 'filter-cat': U.filter = { categoryId: id }; U.page = 'list'; render(); return;
      case 'filter-reimburse': U.filter = U.filter.reimburse ? {} : { reimburse: 'pending' }; render(); return;
      case 'filter-more': toast('筛选：分类 / 账户 / 金额区间 / 标签 / 待报销 / 时间'); return;
      case 'clear-filter': U.filter = {}; render(); return;
      case 'recurring-confirm': confirmRecurring(id); return;
      case 'recurring-skip': {
        const it = S.pendingItems.find((x) => x.id === id);
        if (it) { it.status = 'resolved'; it.resolvedAt = new Date().toISOString(); persist(); render(); toast('已跳过本期，不影响统计'); }
        return;
      }
      case 'card-repay': toast('已跳转到还款记账，分类预填「还款」'); U.entry = blankEntry(); U.sheet = 'entry'; render(); return;
      case 'resolve': resolveConflict(el.dataset.side); return;
      case 'inbox-later': toast('保留在待处理，不会自动忽略'); return;
      case 'undo-now': undoNow(); return;
      case 'undo-picker': U.undoPicker = !U.undoPicker; render(); return;
      case 'undo-pick-cat': {
        if (U.undo) {
          const t = S.transactions.find((x) => x.id === U.undo.txnId);
          if (t) { t.categoryId = id; t.version = (t.version || 1) + 1; }
          U.undo.label = `已记 ${catOf(id).name} ${C.formatCents(t ? t.amountCents : 0)}`;
          U.undoPicker = false;
          U.undo.startedAt = Date.now(); // 重新计时，改分类也是一次决定
          persist(); render(); startTicker();
        }
        return;
      }
      case 'retry': U.mode = 'normal'; render(); return;
      case 'reset': {
        localStorage.removeItem(KEY);
        S = seed();
        U.page = 'home'; U.sheet = null; U.undo = null; U.detailId = null;
        persist(); render(); toast('已重置为种子数据');
        return;
      }
      case 'add-tag': {
        const name = (U.tagDraft || '').trim();
        if (!name) return;
        const tg = { id: uid('t_'), bookId: U.activeBook, name, color: '#1F6F5C', useCount: 1 };
        S.tags.push(tg);
        const t = S.transactions.find((x) => x.id === U.detailId);
        if (t) t.tags = Array.from(new Set([...(t.tags || []), tg.id]));
        U.tagDraft = '';
        persist(); render(); return;
      }
      case 'toggle-tag': {
        const t = S.transactions.find((x) => x.id === U.detailId);
        if (!t) return;
        t.tags = t.tags || [];
        const i = t.tags.indexOf(id);
        if (i >= 0) t.tags.splice(i, 1); else t.tags.push(id);
        persist(); render(); return;
      }
      case 'save-refund': saveRefund(); return;
      case 'apply-conflict': return;
      default: return;
    }
  });

  // 长按 ⌫ 清空
  document.addEventListener('pointerdown', function (e) {
    const el = e.target.closest('[data-longclear]');
    if (!el) return;
    el._t = setTimeout(() => { U.entry.amountStr = ''; render(); toast('已清空金额'); }, 600);
  });
  document.addEventListener('pointerup', function (e) {
    const el = e.target.closest('[data-longclear]');
    if (el && el._t) clearTimeout(el._t);
  });

  document.addEventListener('input', function (e) {
    const b = e.target.dataset.bind;
    if (!b) return;
    if (b === 'entry.note') U.entry.note = e.target.value;
    else if (b === 'tagDraft') U.tagDraft = e.target.value;
    else if (b === 'refundDraft') U.refundDraft = e.target.value;
    else if (b === 'budgetDraft') U.budgetDraft = e.target.value;
    else if (b === 'searchDraft') U.searchDraft = e.target.value;
  });

  document.addEventListener('keydown', function (e) {
    if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'z') {
      e.preventDefault(); undoLast(); return;
    }
    if (U.sheet !== 'entry') return;
    if (/^[0-9]$/.test(e.key)) { e.preventDefault(); U.entry.amountStr = (U.entry.amountStr === '0' ? '' : U.entry.amountStr) + e.key; render(); }
    else if (e.key === '.') { e.preventDefault(); if (!U.entry.amountStr.includes('.')) U.entry.amountStr = (U.entry.amountStr || '0') + '.'; render(); }
    else if (e.key === 'Backspace') { e.preventDefault(); U.entry.amountStr = U.entry.amountStr.slice(0, -1); render(); }
    else if (e.key === 'Enter') { e.preventDefault(); saveEntry(); }
  });

  // 侧栏控制
  document.getElementById('theme-switch').addEventListener('click', (e) => {
    const b = e.target.closest('[data-theme-set]'); if (!b) return;
    U.theme = b.dataset.themeSet; S.settings.theme = U.theme; persist();
    document.querySelectorAll('#theme-switch button').forEach((x) => x.classList.toggle('on', x === b));
    render();
  });
  document.getElementById('mode-switch').addEventListener('click', (e) => {
    const b = e.target.closest('[data-mode]'); if (!b) return;
    U.mode = b.dataset.mode;
    document.querySelectorAll('#mode-switch button').forEach((x) => x.classList.toggle('on', x === b));
    if (U.mode === 'empty') { U.page = 'home'; }
    render();
  });
  document.getElementById('reset').addEventListener('click', () => {
    localStorage.removeItem(KEY); S = seed(); U.page = 'home'; U.sheet = null; U.undo = null; U.history = [];
    persist(); render(); toast('已重置');
  });
  document.getElementById('do-undo').addEventListener('click', undoLast);

  // ---------------- 启动 ----------------
  // URL 参数：?page=list&sheet=entry&mode=overflow&theme=dark
  try {
    const Q = new URLSearchParams(location.search);
    if (Q.get('theme') === 'dark') U.theme = 'dark';
    if (Q.get('mode')) U.mode = Q.get('mode');
    if (Q.get('page')) U.page = Q.get('page');
    if (Q.get('book')) U.activeBook = Q.get('book');
    if (Q.get('sheet')) {
      U.sheet = Q.get('sheet');
      if (U.sheet === 'entry' && !U.entry) U.entry = blankEntry();
    }
    if (Q.get('txn') === 'first') U.detailId = S.transactions[0] && S.transactions[0].id;
  } catch (e) {}

  document.documentElement.setAttribute('data-theme', U.theme);
  coldStartSweep();
  render();
  if (U.toast) setTimeout(() => { U.toast = null; render(); }, 2600);
})();

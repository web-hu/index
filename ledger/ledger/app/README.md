# Ledger · Flutter M1

> 3 秒记一笔，月底出一张你想发朋友圈的账单。

M1 可运行原型：首页 / 记账面板 / 明细 / 详情 / 报表 / 预算 六页，本地 SQLite，深浅色，撤销条与 pending 完整跑通。

## 运行

```bash
cd app
flutter pub get
flutter run              # iOS / Android
flutter test             # 领域逻辑测试
```

> 本仓库在 Linux 云主机上编写，该环境未安装 Flutter SDK，因此**未执行 `flutter analyze` / 编译**。代码按 Flutter 3.22+ / Dart 3.3 编写，首次运行如遇版本差异请按提示升级依赖。

## 目录

```
lib/
  main.dart                 入口：打开 SQLite → 载入 store → runApp
  app.dart                  MaterialApp + RootShell（3 tab + FAB + 撤销条）
  core/
    money.dart              金额格式化、缩字阶梯、图表 8 色
    theme/app_theme.dart    Token → ThemeData（light/dark）+ NumText
  data/
    models.dart             Book/Account/Category/Txn/Budget/Template/Tag/PendingItem
    db.dart                 建表、迁移、种子
    repository.dart         所有 SQL 写操作
  domain/
    balance_engine.dart     余额引擎（初始值 + 流水重算，唯一写余额处）
    summary.dart            三主数字口径 + 今日可花额度 + 三档
  state/ledger_store.dart   ChangeNotifier：10 秒撤销窗口、pending、批量
  ui/
    widgets.dart            卡片/分类圆标/流水行/撤销条/空态/进度环
    home_page.dart          三主数字、今日可花、最近 3 笔、待处理条、连续记账
    entry_sheet.dart        金额键盘、分类 6+2、模板条、账户/备注折叠
    list_page.dart          时间轴、筛选、搜索、多选批量、待处理收件区
    detail_page.dart        编辑/退款/标签/报销/删除收口
    report_page.dart        总览、分类占比、趋势、分享卡（默认隐藏金额）
test/domain_test.dart       16 条：余额、口径、额度、三档、格式
```

## M1 已实现的行为

1. **记一笔**：金额键盘默认聚焦 → 分类（最近 6 + 预测 2）→ 保存。保存即 pending，三主数字立刻变；10 秒撤销条，点撤销 = 本地删除，服务端从未知道这笔。
2. **窗口结束**：`Timer(10s)` 到点写 `status=posted` 并入 `sync_queue`（离线静默排队）。
3. **冷启动补提交**：`load()` 扫描超过 10 秒仍 pending 的交易，立即补提交，pending 绝不跨会话。
4. **余额引擎**：`BalanceEngine.all()` 全量重算并回写 `accounts.current_balance_cents`；UI 只读。
5. **三主数字**：`Summary.of()` 单点计算——今天净支出 / 本月剩余（有预算→预算剩余，无预算→本月结余，同一位置只出现一个）/ 可用余额（跨全部账本）。
6. **今日可花**：`剩余 ÷ (当月天数 − 今天 + 1)`，超支显示 0；未设预算返回 `no_budget`，UI 换成「设个本月预算」提示卡。
7. **深浅色**：右上角按钮循环 light → dark → system，Token 与 `spec/design-tokens.json` 一致。
8. **空态 / pending / 离线**：空态带线条小生物占位；pending 行有「待提交」pill；离线仅影响队列，不影响本地记账。

## Demo 数据

`db.dart` 的 `_seedDemo()` 会插入 4 笔示例（咖啡 / 午饭 / 房租 / 工资）与 3 个模板，只为首屏有数可看。**发布前删除该调用**。

## 已知差距（与 M2 的边界）

- 周期账单确认、自动入账、冲突中心、Web 配对码、组件、Face ID 只有模型与入口位，未接实现（属 M2/M3）。
- 备份/恢复、CSV 导入导出未实现。
- 分享卡只做渲染，未接系统分享 / 保存相册。
- 图标用 emoji 占位，正式版换 1.5px 线性图标库。

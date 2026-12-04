import 'package:material_ui/material_ui.dart';

/// 首页依赖它知道“从别的页面回来了”，用来重播 AI 入口动画。
final RouteObserver<PageRoute<dynamic>> appRouteObserver =
    RouteObserver<PageRoute<dynamic>>();

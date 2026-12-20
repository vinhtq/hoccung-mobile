import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Draws a widget off screen at a fixed width and returns it as a PNG, with its logical size.
/// Used to put questions (TeX, graphs) on a printed worksheet exactly as the app shows them.
Future<(Uint8List, Size)> renderWidgetToPng(
  Widget widget, {
  required double width,
  double pixelRatio = 2.5,
}) async {
  final boundary = RenderRepaintBoundary();
  final view = ui.PlatformDispatcher.instance.implicitView ?? ui.PlatformDispatcher.instance.views.first;
  final renderView = RenderView(
    view: view,
    child: RenderPositionedBox(alignment: Alignment.topLeft, child: boundary),
    configuration: ViewConfiguration(
      logicalConstraints: BoxConstraints.tight(Size(width, 20000)),
      physicalConstraints: BoxConstraints.tight(Size(width, 20000)),
      devicePixelRatio: 1,
    ),
  );
  final pipeline = PipelineOwner()..rootNode = renderView;
  renderView.prepareInitialFrame();
  final build = BuildOwner(focusManager: FocusManager());
  final root = RenderObjectToWidgetAdapter<RenderBox>(
    container: boundary,
    // Unconstrained: the picture is as tall as the content, not the 20000 px canvas.
    child: UnconstrainedBox(
      alignment: Alignment.topLeft,
      child: MediaQuery(
        data: const MediaQueryData(),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Theme(
            data: buildTheme(),
            child: Material(
              color: Colors.white,
              child: DefaultTextStyle(
                style: const TextStyle(fontFamily: 'BeVietnamPro', color: Colors.black, fontSize: 15),
                child: SizedBox(width: width, child: widget),
              ),
            ),
          ),
        ),
      ),
    ),
  ).attachToRenderTree(build);
  build
    ..buildScope(root)
    ..finalizeTree();
  pipeline
    ..flushLayout()
    ..flushCompositingBits()
    ..flushPaint();
  final size = boundary.size;
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return (data!.buffer.asUint8List(), size);
}

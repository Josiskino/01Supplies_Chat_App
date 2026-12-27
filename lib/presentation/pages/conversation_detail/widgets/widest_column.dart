import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A column as wide as its widest child, every child stretched to that width.
///
/// A bubble that quotes a long message, or shows a link preview, is wider
/// than its own short text. In a plain [Column] the text kept its natural
/// width, so the time and read receipt laid at the end of that text sat in
/// the middle of the bubble instead of its bottom-right corner.
/// [CrossAxisAlignment.stretch] cannot help: it stretches to the maximum
/// width the bubble may take, not to the width its content needs, and the
/// text measures itself with a [LayoutBuilder], which rules out
/// [IntrinsicWidth].
///
/// Children are laid out loosely first, then those narrower than the widest
/// are laid out again at its exact width.
class WidestColumn extends MultiChildRenderObjectWidget {
  const WidestColumn({super.key, super.children});

  @override
  RenderObject createRenderObject(BuildContext context) => RenderWidestColumn();
}

class _WidestColumnParentData extends ContainerBoxParentData<RenderBox> {}

class RenderWidestColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _WidestColumnParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _WidestColumnParentData> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _WidestColumnParentData) {
      child.parentData = _WidestColumnParentData();
    }
  }

  Iterable<RenderBox> get _children sync* {
    var child = firstChild;
    while (child != null) {
      yield child;
      child = childAfter(child);
    }
  }

  @override
  void performLayout() {
    final loose = BoxConstraints(maxWidth: constraints.maxWidth);
    var width = 0.0;
    for (final child in _children) {
      child.layout(loose, parentUsesSize: true);
      width = math.max(width, child.size.width);
    }
    width = constraints.constrainWidth(width);
    var y = 0.0;
    for (final child in _children) {
      if (child.size.width != width) {
        child.layout(
          BoxConstraints.tightFor(width: width),
          parentUsesSize: true,
        );
      }
      (child.parentData! as _WidestColumnParentData).offset = Offset(0, y);
      y += child.size.height;
    }
    size = constraints.constrain(Size(width, y));
  }

  @override
  double computeMinIntrinsicWidth(double height) => _children.fold(
    0,
    (width, child) => math.max(width, child.getMinIntrinsicWidth(height)),
  );

  @override
  double computeMaxIntrinsicWidth(double height) => _children.fold(
    0,
    (width, child) => math.max(width, child.getMaxIntrinsicWidth(height)),
  );

  @override
  double computeMinIntrinsicHeight(double width) => _children.fold(
    0,
    (height, child) => height + child.getMinIntrinsicHeight(width),
  );

  @override
  double computeMaxIntrinsicHeight(double width) => _children.fold(
    0,
    (height, child) => height + child.getMaxIntrinsicHeight(width),
  );

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

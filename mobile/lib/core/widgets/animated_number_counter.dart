import 'dart:async';

import 'package:flutter/material.dart';

/// Animates a numeric value only when its caller supplies a new trigger.
/// Unrelated refreshes (startup, wallet/month changes) snap to the new value.
class AnimatedNumberCounter extends StatefulWidget {
  const AnimatedNumberCounter({
    super.key,
    required this.value,
    required this.animationTrigger,
    required this.formatValue,
    required this.style,
    this.duration = const Duration(milliseconds: 700),
    this.holdUntriggeredChanges = false,
    this.untriggeredChangeTimeout = const Duration(milliseconds: 400),
    this.decreaseColor = const Color(0xFFFF8A80),
    this.increaseColor = const Color(0xFF69F0AE),
  });

  final int value;
  final Object? animationTrigger;
  final String Function(int value) formatValue;
  final TextStyle style;
  final Duration duration;
  final bool holdUntriggeredChanges;
  final Duration untriggeredChangeTimeout;
  final Color decreaseColor;
  final Color increaseColor;

  @override
  State<AnimatedNumberCounter> createState() => _AnimatedNumberCounterState();
}

class _AnimatedNumberCounterState extends State<AnimatedNumberCounter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late int _displayedValue;
  late Object? _trigger;
  int _from = 0;
  int _to = 0;
  int _direction = 0;
  Timer? _snapTimer;

  @override
  void initState() {
    super.initState();
    _displayedValue = widget.value;
    _trigger = widget.animationTrigger;
    _from = _displayedValue;
    _to = _displayedValue;
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..addListener(_updateDisplayedValue);
  }

  @override
  void didUpdateWidget(covariant AnimatedNumberCounter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    final hasNewTrigger = widget.animationTrigger != _trigger;
    _trigger = widget.animationTrigger;

    if (hasNewTrigger && _displayedValue != widget.value) {
      _snapTimer?.cancel();
      if (MediaQuery.disableAnimationsOf(context)) {
        _snapTo(widget.value);
      } else {
        _animateTo(widget.value);
      }
      return;
    }
    if (oldWidget.value == widget.value) return;

    if (widget.holdUntriggeredChanges && !hasNewTrigger) {
      _controller.stop();
      _snapTimer?.cancel();
      if (MediaQuery.disableAnimationsOf(context)) {
        _snapTo(widget.value);
      } else {
        _snapTimer = Timer(widget.untriggeredChangeTimeout, () {
          if (mounted) setState(() => _snapTo(widget.value));
        });
      }
      return;
    }

    _snapTo(widget.value);
  }

  void _animateTo(int value) {
    // Start from the currently painted number so rapid writes merge smoothly.
    _controller.stop();
    _from = _displayedValue;
    _to = value;
    _direction = _to.compareTo(_from);
    if (_direction == 0) return;
    _controller.forward(from: 0);
  }

  void _snapTo(int value) {
    _controller.stop();
    _displayedValue = value;
    _from = value;
    _to = value;
    _direction = 0;
  }

  void _updateDisplayedValue() {
    final t = Curves.easeOutCubic.transform(_controller.value);
    _displayedValue = (_from + (_to - _from) * t).round();
  }

  @override
  void dispose() {
    _snapTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final color = _direction < 0
            ? widget.decreaseColor
            : widget.increaseColor;
        final tintStrength = (1 - _controller.value).clamp(0.0, 1.0);
        return Text(
          widget.formatValue(_displayedValue),
          style: widget.style.copyWith(
            color: _direction == 0
                ? widget.style.color
                : Color.lerp(widget.style.color, color, 0.72 * tintStrength),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        );
      },
    );
  }
}

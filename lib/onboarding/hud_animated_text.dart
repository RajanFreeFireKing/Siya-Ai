import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'onboarding_theme.dart';

class _HudWordToken {
  const _HudWordToken({
    required this.word,
    required this.isEmphasis,
    required this.delayMs,
  });

  final String word;
  final bool isEmphasis;
  final double delayMs;
}

class _ParsedHudLines {
  const _ParsedHudLines({required this.lines, required this.totalDurationMs});

  final List<List<_HudWordToken>> lines;
  final double totalDurationMs;
}

/// Parses `*emphasis*` markup and assigns per-word weights matching Maya's HUD algorithm:
/// `spanMs = max(0, cueDurationMs * 0.86 - 520)`, word weight = `max(3, alnum)` + punctuation pause.
_ParsedHudLines _parseHudText(String rawText, int durationMs) {
  final paragraphs = rawText.split('\n');
  final rawLines = <List<({String word, bool em, double weight})>>[];
  var totalWeight = 0.0;

  final alnumRe = RegExp(r'[A-Za-z0-9\u0900-\u097F]');

  for (final para in paragraphs) {
    final lineTokens = <({String word, bool em, double weight})>[];
    var inEm = false;
    final buf = StringBuffer();
    final rawSegments = <({String text, bool em})>[];

    for (var i = 0; i < para.length; i++) {
      final ch = para[i];
      if (ch == '*') {
        if (buf.isNotEmpty) {
          rawSegments.add((text: buf.toString(), em: inEm));
          buf.clear();
        }
        inEm = !inEm;
      } else {
        buf.write(ch);
      }
    }
    if (buf.isNotEmpty) {
      rawSegments.add((text: buf.toString(), em: inEm));
    }

    for (final seg in rawSegments) {
      final words = seg.text.trim().split(RegExp(r'\s+'));
      for (final w in words) {
        if (w.isEmpty) continue;
        final alnumCount = alnumRe.allMatches(w).length;
        var weight = math.max(3, alnumCount).toDouble();
        final last = w[w.length - 1];
        if (',;:،—'.contains(last)) {
          weight += 4.0;
        } else if ('.!?।۔…'.contains(last)) {
          weight += 7.0;
        }
        totalWeight += weight;
        lineTokens.add((word: w, em: seg.em, weight: weight));
      }
    }
    rawLines.add(lineTokens);
  }

  final spanMs = math.max(0.0, durationMs * 0.86 - 520.0);
  final outLines = <List<_HudWordToken>>[];
  var prefixWeight = 0.0;

  for (final line in rawLines) {
    final tokens = <_HudWordToken>[];
    for (final item in line) {
      final delay = totalWeight > 0 ? spanMs * (prefixWeight / totalWeight) : 0.0;
      prefixWeight += item.weight;
      tokens.add(_HudWordToken(
        word: item.word,
        isEmphasis: item.em,
        delayMs: delay,
      ));
    }
    outLines.add(tokens);
  }

  return _ParsedHudLines(
    lines: outLines,
    totalDurationMs: spanMs + 560.0,
  );
}

/// Word-by-word animated caption renderer with crisp drop shadows, accent highlight gradients,
/// and `520ms` opacity, slide-up, and Gaussian blur settle.
class HudAnimatedText extends StatefulWidget {
  const HudAnimatedText({
    super.key,
    required this.text,
    required this.durationMs,
    this.style,
    this.accentColor = OnbColors.ice,
    this.deepAccentColor = OnbColors.primary,
    this.textAlign = TextAlign.center,
    this.revealImmediately = false,
  });

  final String text;
  final int durationMs;
  final TextStyle? style;
  final Color accentColor;
  final Color deepAccentColor;
  final TextAlign textAlign;
  final bool revealImmediately;

  @override
  State<HudAnimatedText> createState() => _HudAnimatedTextState();
}

class _HudAnimatedTextState extends State<HudAnimatedText>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late _ParsedHudLines _parsed;
  double _elapsedMs = 0.0;
  Duration? _lastTick;

  @override
  void initState() {
    super.initState();
    _parsed = _parseHudText(widget.text, widget.durationMs);
    _ticker = createTicker(_onTick);
    _startOrComplete();
  }

  @override
  void didUpdateWidget(covariant HudAnimatedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.durationMs != widget.durationMs ||
        oldWidget.revealImmediately != widget.revealImmediately) {
      _parsed = _parseHudText(widget.text, widget.durationMs);
      _lastTick = null;
      _elapsedMs = widget.revealImmediately ? _parsed.totalDurationMs + 100.0 : 0.0;
      _startOrComplete();
    }
  }

  void _startOrComplete() {
    if (widget.revealImmediately) {
      _elapsedMs = _parsed.totalDurationMs + 100.0;
      if (_ticker.isActive) _ticker.stop();
      return;
    }
    _elapsedMs = 0.0;
    if (!_ticker.isActive) _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final prev = _lastTick;
    _lastTick = elapsed;
    final dtMs = prev == null
        ? 16.0
        : ((elapsed - prev).inMicroseconds / 1000.0).clamp(0.0, 60.0);
    _elapsedMs += dtMs;
    if (_elapsedMs >= _parsed.totalDurationMs + 60.0) {
      _elapsedMs = _parsed.totalDurationMs + 60.0;
      _ticker.stop();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseStyle = (widget.style ?? OnbType.hudStatement).copyWith(
      shadows: OnbType.softTextShadow,
    );
    final fontSize = baseStyle.fontSize ?? 21.0;
    final slideDist = fontSize * 0.25;
    final wordGap = fontSize * 0.24;
    final runGap = fontSize * 0.16;
    final wrapAlign = switch (widget.textAlign) {
      TextAlign.left || TextAlign.start => WrapAlignment.start,
      TextAlign.right || TextAlign.end => WrapAlignment.end,
      _ => WrapAlignment.center,
    };
    final crossAlign = switch (widget.textAlign) {
      TextAlign.left || TextAlign.start => CrossAxisAlignment.start,
      TextAlign.right || TextAlign.end => CrossAxisAlignment.end,
      _ => CrossAxisAlignment.center,
    };

    final emphasisGrad = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        OnbColors.white,
        widget.accentColor,
        Color.lerp(widget.accentColor, widget.deepAccentColor, 0.55)!,
      ],
      stops: const [0.0, 0.55, 1.0],
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: crossAlign,
      children: [
        for (var l = 0; l < _parsed.lines.length; l++) ...[
          if (l > 0) SizedBox(height: fontSize * 0.22),
          Wrap(
            alignment: wrapAlign,
            spacing: wordGap,
            runSpacing: runGap,
            children: _parsed.lines[l].map((token) {
              final raw = ((_elapsedMs - token.delayMs) / 520.0).clamp(0.0, 1.0);
              final f = Curves.easeOutCubic.transform(raw);
              final dy = slideDist * (1.0 - f);
              final sigma = (1.0 - f) * 4.0;

              Widget wordWidget;
              if (token.isEmphasis) {
                final emStyle = baseStyle.copyWith(fontWeight: FontWeight.w700);
                // Render outer accent halo + dark legibility shadow cleanly underneath ShaderMask
                wordWidget = Stack(
                  children: [
                    Text(
                      token.word,
                      style: emStyle.copyWith(
                        color: Colors.transparent,
                        shadows: [
                          Shadow(
                            color: Colors.black.withOpacity(0.75),
                            blurRadius: 8,
                            offset: const Offset(0, 1.5),
                          ),
                          Shadow(
                            color: widget.accentColor.withOpacity(0.65),
                            blurRadius: 16,
                          ),
                        ],
                      ),
                    ),
                    ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (bounds) => emphasisGrad.createShader(
                        Rect.fromLTWH(
                          0,
                          0,
                          math.max(1.0, bounds.width),
                          math.max(1.0, bounds.height),
                        ),
                      ),
                      child: Text(token.word, style: emStyle.copyWith(color: Colors.white, shadows: const [])),
                    ),
                  ],
                );
              } else {
                wordWidget = Text(token.word, style: baseStyle);
              }

              if (sigma > 0.08) {
                wordWidget = ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                  child: wordWidget,
                );
              }

              if (f < 0.999) {
                wordWidget = Opacity(
                  opacity: f,
                  child: Transform.translate(
                    offset: Offset(0, dy),
                    child: wordWidget,
                  ),
                );
              }

              return wordWidget;
            }).toList(),
          ),
        ],
      ],
    );
  }
}

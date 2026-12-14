import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'onboarding_theme.dart';

class _HudLine {
  const _HudLine(this.tokens);
  final List<_HudToken> tokens;
}

class _HudToken {
  const _HudToken({
    required this.word,
    required this.emphasis,
    required this.index,
  });

  final String word;
  final bool emphasis;
  final int index;
}

class _ParsedHud {
  const _ParsedHud({required this.lines, required this.totalWords});
  final List<_HudLine> lines;
  final int totalWords;
}

_ParsedHud _parseHudText(String raw) {
  final rawLines = raw.split('\n');
  final lines = <_HudLine>[];
  int wordIndex = 0;

  final segmentReg = RegExp(r'\*([^*]+)\*|([^*]+)');
  for (final rawLine in rawLines) {
    final tokens = <_HudToken>[];
    for (final match in segmentReg.allMatches(rawLine)) {
      final emphPart = match.group(1);
      final plainPart = match.group(2);
      final isEmph = emphPart != null;
      final chunk = (emphPart ?? plainPart ?? '').trim();
      if (chunk.isEmpty) continue;
      for (final word in chunk.split(RegExp(r'\s+'))) {
        if (word.isEmpty) continue;
        tokens.add(
          _HudToken(word: word, emphasis: isEmph, index: wordIndex++),
        );
      }
    }
    if (tokens.isNotEmpty) {
      lines.add(_HudLine(tokens));
    }
  }

  return _ParsedHud(lines: lines, totalWords: wordIndex);
}

/// Open-space celestial word-by-word HUD typography synced directly to
/// hardware `MediaPlayer.currentPositionMs` when [positionMs] is supplied.
class HudAnimatedText extends StatefulWidget {
  const HudAnimatedText({
    super.key,
    required this.text,
    required this.durationMs,
    this.positionMs,
    this.style = OnbType.hudStatement,
    this.accentColor = OnbColors.ice,
    this.deepAccentColor = OnbColors.primary,
    this.textAlign = TextAlign.center,
    this.wordFadeMs = 240,
  });

  final String text;
  final int durationMs;
  final int? positionMs;
  final TextStyle style;
  final Color accentColor;
  final Color deepAccentColor;
  final TextAlign textAlign;
  final int wordFadeMs;

  @override
  State<HudAnimatedText> createState() => _HudAnimatedTextState();
}

class _HudAnimatedTextState extends State<HudAnimatedText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fallbackCtrl;
  late _ParsedHud _parsed;

  @override
  void initState() {
    super.initState();
    _parsed = _parseHudText(widget.text);
    _fallbackCtrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: math.max(300, widget.durationMs)),
    );
    if (widget.positionMs == null) {
      _fallbackCtrl.forward(from: 0.0);
    }
  }

  @override
  void didUpdateWidget(covariant HudAnimatedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    final textChanged = oldWidget.text != widget.text;
    final durChanged = oldWidget.durationMs != widget.durationMs;
    if (textChanged) {
      _parsed = _parseHudText(widget.text);
    }
    if (durChanged) {
      _fallbackCtrl.duration =
          Duration(milliseconds: math.max(300, widget.durationMs));
    }
    if (widget.positionMs == null && (textChanged || durChanged)) {
      _fallbackCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _fallbackCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_parsed.totalWords == 0) {
      return const SizedBox.shrink();
    }

    if (widget.positionMs != null) {
      return _buildAtElapsed(widget.positionMs!.toDouble());
    }

    return AnimatedBuilder(
      animation: _fallbackCtrl,
      builder: (BuildContext context, _) {
        final totalMs = math.max(300, widget.durationMs).toDouble();
        return _buildAtElapsed(_fallbackCtrl.value * totalMs);
      },
    );
  }

  Widget _buildAtElapsed(double elapsedMs) {
    final n = _parsed.totalWords;
    final dur = math.max(350, widget.durationMs).toDouble();
    final fadeWindow = widget.wordFadeMs.toDouble().clamp(120.0, 320.0);
    // Spread word reveals across active speech span so first word starts immediately
    // at elapsedMs == 0 and final word completes ~14% before clip end.
    final speechSpan = math.max(80.0, dur * 0.84 - fadeWindow);

    final wrapAlign = switch (widget.textAlign) {
      TextAlign.left || TextAlign.start => WrapAlignment.start,
      TextAlign.right || TextAlign.end => WrapAlignment.end,
      _ => WrapAlignment.center,
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: switch (widget.textAlign) {
        TextAlign.left || TextAlign.start => CrossAxisAlignment.start,
        TextAlign.right || TextAlign.end => CrossAxisAlignment.end,
        _ => CrossAxisAlignment.center,
      },
      children: _parsed.lines.map((_HudLine line) {
        return Wrap(
          alignment: wrapAlign,
          runAlignment: wrapAlign,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 7,
          runSpacing: 2,
          children: line.tokens.map((_HudToken token) {
            final startMs = n <= 1
                ? 0.0
                : (token.index / (n - 1)) * speechSpan;
            // Word 0 starts slightly pre-lit so no empty frame flash occurs on playback start.
            final rawP = token.index == 0 && elapsedMs >= 0
                ? ((elapsedMs + 90.0) / fadeWindow).clamp(0.0, 1.0)
                : ((elapsedMs - startMs) / fadeWindow).clamp(0.0, 1.0);
            final p = Curves.easeOutCubic.transform(rawP);
            final yShift = (1.0 - p) * 6.5;

            return Opacity(
              opacity: p,
              child: Transform.translate(
                offset: Offset(0, yShift),
                child: token.emphasis
                    ? _EmphasisWord(
                        word: token.word,
                        style: widget.style,
                        accentColor: widget.accentColor,
                        deepAccentColor: widget.deepAccentColor,
                        glowStrength: p,
                      )
                    : Text(
                        token.word,
                        style: widget.style.copyWith(
                          color: OnbColors.white,
                          shadows: OnbType.openTextShadows,
                        ),
                      ),
              ),
            );
          }).toList(growable: false),
        );
      }).toList(growable: false),
    );
  }
}

class _EmphasisWord extends StatelessWidget {
  const _EmphasisWord({
    required this.word,
    required this.style,
    required this.accentColor,
    required this.deepAccentColor,
    required this.glowStrength,
  });

  final String word;
  final TextStyle style;
  final Color accentColor;
  final Color deepAccentColor;
  final double glowStrength;

  @override
  Widget build(BuildContext context) {
    final textStyle = style.copyWith(
      color: Colors.white,
      fontWeight: FontWeight.w700,
      shadows: <Shadow>[
        const Shadow(
          color: Color(0xD9000000),
          blurRadius: 12,
          offset: Offset(0, 2),
        ),
        Shadow(
          color: deepAccentColor.withOpacity(0.55 * glowStrength),
          blurRadius: 18,
        ),
      ],
    );

    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (Rect bounds) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          accentColor,
          OnbColors.white,
          accentColor.withOpacity(0.95),
        ],
        stops: const <double>[0.0, 0.55, 1.0],
      ).createShader(bounds),
      child: Text(word, style: textStyle),
    );
  }
}

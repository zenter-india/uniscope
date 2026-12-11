import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/home/feed/rich_text.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post_card.dart';

double _fit(String text, {double w = 300, double h = 120}) {
  final theme = kScopeThemes.first;
  return cardTextFit(
    text: text,
    base: scopeTextStyle(
      theme,
      kDefaultSizeLevel,
      false,
      type: PostType.insight,
    ),
    align: TextAlign.left,
    theme: theme,
    maxW: w,
    maxH: h,
    scaler: TextScaler.noScaling,
  );
}

void main() {
  test('the card is about 60% as tall as it is wide', () {
    expect(ScopePostCard.cardAspect, closeTo(0.6, 0.001));
  });

  test('a short post is not shrunk', () {
    expect(_fit('Short and sweet.'), 1.0);
  });

  test('the more letters, the smaller the words, never below the minimum', () {
    final some = _fit('Some words that go on for a while. ' * 3);
    final many = _fit('Some words that go on for a while. ' * 8);
    final most = _fit('Some words that go on for a while. ' * 30);
    expect(some, lessThan(1.0));
    expect(many, lessThan(some));
    expect(most, lessThanOrEqualTo(many));
    // never smaller than the readable minimum
    final base = scopeTextStyle(
      kScopeThemes.first,
      kDefaultSizeLevel,
      false,
      type: PostType.insight,
    ).fontSize!;
    expect(most * base, greaterThanOrEqualTo(kMinCardTextPx - 0.01));
  });

  test('the words fit the box once shrunk', () {
    final theme = kScopeThemes.first;
    final text = 'A thought that keeps going and going. ' * 5;
    final base = scopeTextStyle(
      theme,
      kDefaultSizeLevel,
      false,
      type: PostType.insight,
    );
    final f = _fit(text);
    final tp = TextPainter(
      text: TextSpan(
        children: scopeSpans(
          text,
          base.copyWith(fontSize: base.fontSize! * f),
          theme,
          sizeOf: (l) => sizePx(l) * f,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 300);
    expect(tp.height, lessThanOrEqualTo(120.5));
  });
}

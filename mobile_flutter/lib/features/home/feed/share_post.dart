import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/referrals_api.dart';
import 'scope_post.dart';

/// The text copied when someone shares a post. Every shared post carries the
/// sharer's own Refer & Earn link (when the programme is on), so each share can
/// bring in a new sign-up that rewards the person who shared it.
Future<String> postShareText(WidgetRef ref, ScopePost p) async {
  final options = p.poll == null
      ? ''
      : '\n\n${[for (final o in p.poll!.options) '- ${o.text}'].join('\n')}';
  final base =
      '${plainPostText(p.text)}$options\n\n- ${p.author.displayName} on Uniscope';

  String? link;
  try {
    final summary = await ref
        .read(referralsProvider.future)
        .timeout(const Duration(seconds: 2));
    if (summary.enabled && (summary.link ?? '').isNotEmpty) {
      // The sharer's invite link plus the post: with the app installed it
      // opens the post, without it the invite page sends them to download.
      link = '${summary.link}?post=${Uri.encodeQueryComponent(p.id)}';
    }
  } catch (_) {
    // No link is better than a stuck share button.
  }
  return link == null
      ? base
      : '$base\n\nRead it on Uniscope: $link';
}

/// Opens the phone's own share sheet with the post and the sharer's link.
/// Where there is no share sheet (some browsers, desktop) the text is copied
/// instead. Returns true when it was copied, so the caller can say so.
Future<bool> sharePost(WidgetRef ref, ScopePost p) async {
  final text = await postShareText(ref, p);
  try {
    final res = await SharePlus.instance.share(ShareParams(text: text));
    if (res.status != ShareResultStatus.unavailable) return false;
  } catch (_) {
    // fall through to copying
  }
  await Clipboard.setData(ClipboardData(text: text));
  return true;
}

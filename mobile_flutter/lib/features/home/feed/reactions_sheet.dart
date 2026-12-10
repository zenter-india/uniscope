import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/community_api.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
import 'reaction_badge.dart';
import 'scope_post.dart';

/// Opens the list of who reacted to [post] and what they reacted with. One
/// list, newest first: each person's avatar carries their reaction icon on its
/// corner, and the line under their name says which reaction it was.
Future<void> showReactionsSheet(BuildContext context, ScopePost post) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _ReactionsSheet(post: post),
  );
}

class _ReactionsSheet extends ConsumerStatefulWidget {
  const _ReactionsSheet({required this.post});
  final ScopePost post;

  @override
  ConsumerState<_ReactionsSheet> createState() => _ReactionsSheetState();
}

class _ReactionsSheetState extends ConsumerState<_ReactionsSheet> {
  final _people = <ReactionPerson>[];
  Map<Reaction, int> _counts = const {};
  String? _next;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _counts = widget.post.counts;
    _load();
  }

  Future<void> _load({bool more = false}) async {
    setState(() {
      if (more) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
        _people.clear();
        _next = null;
      }
    });
    try {
      final page = await ref
          .read(communityApiProvider)
          .reactions(widget.post.id, cursor: more ? _next : null);
      if (!mounted) return;
      setState(() {
        _counts = page.counts;
        _people.addAll(page.people);
        _next = page.next;
        _loading = false;
        _loadingMore = false;
      });
    } on CommunityException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  int get _total => _counts.values.fold(0, (sum, n) => sum + n);

  /// The kinds used, most used first (an older Inspiring counts as Spark).
  List<Reaction> get _topKinds {
    final byKind = <Reaction, int>{};
    _counts.forEach((r, n) {
      if (n > 0) byKind[r.shown] = (byKind[r.shown] ?? 0) + n;
    });
    final kinds = byKind.keys.toList()
      ..sort((a, b) => byKind[b]!.compareTo(byKind[a]!));
    return kinds.take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    final total = _total;
    final kinds = _topKinds;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.7,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 8, 10),
            child: Row(
              children: [
                if (kinds.isNotEmpty) ...[
                  _KindStack(kinds: kinds),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    total == 1 ? '1 reaction' : '$total reactions',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          TextButton(
                            onPressed: _load,
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _people.isEmpty
                ? const Center(
                    child: Text(
                      'No reactions yet.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    itemCount: _people.length + (_next != null ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i == _people.length) {
                        return Center(
                          child: _loadingMore
                              ? const Padding(
                                  padding: EdgeInsets.all(AppSpacing.md),
                                  child: CircularProgressIndicator(),
                                )
                              : TextButton(
                                  onPressed: () => _load(more: true),
                                  child: const Text('Show more'),
                                ),
                        );
                      }
                      return _PersonRow(person: _people[i]);
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Overlapping icons of the most used reactions, beside the total.
class _KindStack extends StatelessWidget {
  const _KindStack({required this.kinds});
  final List<Reaction> kinds;

  @override
  Widget build(BuildContext context) {
    const size = 26.0;
    const step = 17.0;
    return SizedBox(
      width: size + (kinds.length - 1) * step,
      height: size,
      child: Stack(
        children: [
          for (var i = kinds.length - 1; i >= 0; i--)
            Positioned(
              left: i * step,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: ReactionBadge(kinds[i], size: size - 3),
              ),
            ),
        ],
      ),
    );
  }
}

/// One person: avatar with their reaction icon on its corner, their name, and
/// a line saying which reaction it was.
class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.person});
  final ReactionPerson person;

  @override
  Widget build(BuildContext context) {
    final u = person.user;
    final r = person.reaction.shown;
    // A mentor's row opens their profile (a student has no profile page).
    final canOpen = u.isMentor && !person.mine;
    return InkWell(
      onTap: !canOpen
          ? null
          : () {
              final router = GoRouter.of(context);
              Navigator.of(context).pop();
              router.push('/mentors/${u.id}');
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 52,
              height: 48,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AppAvatar(
                    name: u.displayName,
                    size: 44,
                    solid: true,
                    avatarUrl: u.avatarUrl,
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: ReactionBadge(r, size: 22),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          person.mine
                              ? '${u.displayName} (you)'
                              : u.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (u.isMentor && u.isVerified) ...[
                        const SizedBox(width: 3),
                        const Icon(
                          Icons.verified_rounded,
                          size: 15,
                          color: AppColors.primary,
                        ),
                      ],
                    ],
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: r.label,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: r.color,
                          ),
                        ),
                        TextSpan(
                          text: [
                            '',
                            u.roleLabel,
                            if (u.detail.isNotEmpty) u.detail,
                          ].join('  ·  '),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

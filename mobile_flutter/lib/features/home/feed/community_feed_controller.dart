import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/community_api.dart';
import '../../../state/auth_controller.dart';
import 'scope_post.dart';

/// Which list of posts: the Home feed, the viewer's own posts, or the posts
/// they saved. Each has its own page.
enum FeedFilter { all, saved, mine }

extension FeedFilterX on FeedFilter {
  String get title => switch (this) {
    FeedFilter.all => 'Community',
    FeedFilter.saved => 'Saved posts',
    FeedFilter.mine => 'My posts',
  };

  /// Whether a freshly written post belongs in this list.
  bool shows(ScopePost p) => this == FeedFilter.all || this == FeedFilter.mine;
}

class CommunityFeedState {
  const CommunityFeedState({
    this.posts = const [],
    this.next,
    this.loading = false,
    this.loadingMore = false,
    this.error,
  });

  final List<ScopePost> posts;
  final String? next;
  final bool loading;
  final bool loadingMore;
  final String? error;

  CommunityFeedState copyWith({
    List<ScopePost>? posts,
    String? next,
    bool clearNext = false,
    bool? loading,
    bool? loadingMore,
    String? error,
    bool clearError = false,
  }) => CommunityFeedState(
    posts: posts ?? this.posts,
    next: clearNext ? null : (next ?? this.next),
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : (error ?? this.error),
  );
}

/// One list of posts (feed, mine or saved), a page at a time, with
/// optimistic Spark and save (the change shows at once and is undone if
/// the server says no).
class CommunityFeedController extends Notifier<CommunityFeedState> {
  CommunityFeedController(this.filter);

  final FeedFilter filter;
  int _generation = 0;

  CommunityApi get _api => ref.read(communityApiProvider);

  /// Stories only live in the Home circles, never as feed cards.
  List<ScopePost> _noStories(List<ScopePost> posts) => [
    for (final p in posts)
      if (p.type != PostType.story) p,
  ];

  @override
  CommunityFeedState build() {
    // A different signed-in account starts from a clean list.
    ref.watch(authControllerProvider.select((s) => s.user?.id));
    Future.microtask(refresh);
    return const CommunityFeedState(loading: true);
  }

  Future<({List<ScopePost> posts, String? next})> _fetch(String? cursor) =>
      _api.list(
        saved: filter == FeedFilter.saved,
        mine: filter == FeedFilter.mine,
        cursor: cursor,
      );

  Future<void> refresh() async {
    final gen = ++_generation;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final page = await _fetch(null);
      if (gen != _generation) return;
      state = state.copyWith(
        posts: _noStories(page.posts),
        next: page.next,
        clearNext: page.next == null,
        loading: false,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(loading: false, error: e.toString());
    }
  }

  Future<void> loadMore() async {
    final cursor = state.next;
    if (cursor == null || state.loadingMore || state.loading) return;
    final gen = _generation;
    state = state.copyWith(loadingMore: true);
    try {
      final page = await _fetch(cursor);
      if (gen != _generation) return;
      state = state.copyWith(
        posts: [...state.posts, ..._noStories(page.posts)],
        next: page.next,
        clearNext: page.next == null,
        loadingMore: false,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(loadingMore: false, error: e.toString());
    }
  }

  void _replace(ScopePost p) {
    state = state.copyWith(
      posts: [for (final x in state.posts) x.id == p.id ? p : x],
    );
  }

  /// Reacts to a post with [next], or takes the reaction back when [next] is
  /// null. Choosing a different reaction replaces the old one; a tap on the
  /// reaction button passes Spark, or null if one is already set. Returns an
  /// error message when the server refused, null on success.
  Future<String?> react(ScopePost p, Reaction? next) async {
    if (next == p.myReaction) return null;
    final counts = Map<Reaction, int>.from(p.counts);
    if (p.myReaction != null) {
      counts[p.myReaction!] = (counts[p.myReaction!] ?? 1) - 1;
    }
    if (next != null) counts[next] = (counts[next] ?? 0) + 1;
    _replace(
      p.copyWith(counts: counts, myReaction: next, clearReaction: next == null),
    );
    try {
      final res = await _api.react(p.id, next);
      final current = state.posts.where((x) => x.id == p.id).firstOrNull;
      if (current != null) {
        _replace(
          current.copyWith(
            counts: res.counts,
            myReaction: res.mine,
            clearReaction: res.mine == null,
          ),
        );
      }
      return null;
    } catch (e) {
      _replace(p);
      return e.toString();
    }
  }

  /// Votes (or changes the vote) in a poll. The new tally shows at once and is
  /// undone if the server says no. Returns an error message, or null.
  Future<String?> votePoll(ScopePost p, String optionId) async {
    final poll = p.poll;
    if (poll == null || poll.closed || poll.myVote == optionId) return null;
    _replace(p.copyWith(poll: poll.withVote(optionId)));
    try {
      final res = await _api.vote(p.id, optionId);
      final current = state.posts.where((x) => x.id == p.id).firstOrNull;
      if (current != null) _replace(current.copyWith(poll: res));
      return null;
    } on CommunityException catch (e) {
      // Ended while the screen was open, or removed: show the server's truth.
      if (e.status == 409 || e.status == 404) {
        await refresh();
      } else {
        _replace(p);
      }
      return e.message;
    } catch (e) {
      _replace(p);
      return e.toString();
    }
  }

  Future<String?> toggleSave(ScopePost p) async {
    final saved = !p.saved;
    if (!saved && filter == FeedFilter.saved) {
      state = state.copyWith(
        posts: state.posts.where((x) => x.id != p.id).toList(),
      );
    } else {
      _replace(p.copyWith(saved: saved));
    }
    try {
      await _api.setSaved(p.id, saved);
      return null;
    } catch (e) {
      if (!saved && filter == FeedFilter.saved) {
        await refresh();
      } else {
        _replace(p);
      }
      return e.toString();
    }
  }

  /// A post the viewer just wrote or edited.
  void upsert(ScopePost p) {
    if (state.posts.any((x) => x.id == p.id)) {
      _replace(p);
    } else if (filter.shows(p)) {
      state = state.copyWith(posts: [p, ...state.posts]);
    }
  }

  void remove(String id) {
    state = state.copyWith(
      posts: state.posts.where((x) => x.id != id).toList(),
    );
  }

  void setCommentCount(String id, int count) {
    final p = state.posts.where((x) => x.id == id).firstOrNull;
    if (p != null) _replace(p.copyWith(commentCount: count));
  }
}

final communityFeedProvider = NotifierProvider.autoDispose
    .family<CommunityFeedController, CommunityFeedState, FeedFilter>(
      CommunityFeedController.new,
    );

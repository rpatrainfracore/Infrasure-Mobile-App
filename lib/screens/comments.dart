import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/styles.dart';
import '../feed/feed.dart';
import '../feed/feed_controller.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/sheet.dart';
import 'reactions.dart';

/// The comments of a post and a field to write one. The sheet is its own route, outside AppScope, so it gets the app.
Future<void> showComments(BuildContext context, AppState s, String postId) => showGlassSheet(context, (_) => _CommentsSheet(feed: s.feed, postId: postId));

const _emojis = [
  '😀', '😂', '🤣', '😊', '😍', '😘', '😎', '🤔', '😅', '😉', '🙂', '😇', //
  '😢', '😭', '😮', '😡', '😴', '🤗', '🤝', '🙏', '👍', '👎', '👏', '🙌', //
  '💪', '👀', '❤️', '💙', '💚', '✨', '🔥', '🎉', '🎂', '🌸', '🌧️', '☀️', //
  '🏏', '⚽', '🚗', '🔧', '💡', '💧', '✅', '❌', '⚠️', '📢', '🏠', '🐶',
];

class _CommentsSheet extends StatefulWidget {
  const _CommentsSheet({required this.feed, required this.postId});
  final FeedController feed;
  final String postId;

  @override
  State<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<_CommentsSheet> {
  List<FeedComment>? _list;
  bool _failed = false, _sending = false, _picker = false;
  String? _error;
  FeedComment? _replyTo, _editing;
  final _open = <String>{}; // parents whose replies show
  final _runs = <String, int>{}; // only the latest tap's answer may settle a comment
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _sent = GlobalKey(); // the row just sent, to scroll to
  String? _sentId;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus && _picker) setState(() => _picker = false);
    });
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _failed = false;
      _list = null;
    });
    try {
      final l = await widget.feed.comments(widget.postId);
      if (mounted) setState(() => _list = l);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _put(FeedComment m) => setState(() => _list = [for (final x in _list!) x.id == m.id ? m : x]);
  FeedComment? _find(String id) => _list?.where((m) => m.id == id).firstOrNull;

  Future<void> _send() async {
    final t = _text.text.trim(), editing = _editing, replyTo = _replyTo;
    if (t.isEmpty || _sending || _list == null) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final n = editing != null ? await widget.feed.editComment(widget.postId, editing.id, t) : await widget.feed.addComment(widget.postId, t, parentId: replyTo?.id);
    if (!mounted) return;
    setState(() => _sending = false);
    if (n == null) {
      // The text stays, to send again.
      setState(() => _error = editing != null ? 'Couldn’t save your edit. Try again.' : 'Couldn’t send your comment. Try again.');
      return;
    }
    if (editing != null) {
      _put(n);
    } else {
      setState(() {
        _list = [...?_list, n];
        _sentId = n.id;
        if (n.parentId != null) _open.add(n.parentId!);
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final row = _sent.currentContext;
        if (row != null && row.mounted) Scrollable.ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd, duration: const Duration(milliseconds: 200));
      });
    }
    _done();
  }

  /// Out of replying or editing, with an empty field.
  void _done() => setState(() {
        _replyTo = _editing = null;
        _picker = false;
        _text.clear();
      });

  void _reply(FeedComment m) {
    setState(() {
      if (_editing != null) _text.clear();
      _editing = null;
      _replyTo = m;
    });
    _focus.requestFocus();
  }

  Future<void> _react(FeedComment m, Reaction? r) async {
    final run = _runs[m.id] = (_runs[m.id] ?? 0) + 1;
    setState(() => _error = null);
    _put(m.copyWith(reactions: m.reactions.withMine(r)));
    final server = await widget.feed.reactToComment(widget.postId, m.id, r);
    final now = _find(m.id);
    if (!mounted || now == null || _runs[m.id] != run) return;
    _put(now.copyWith(reactions: server?.reactions ?? m.reactions));
    if (server == null) setState(() => _error = 'Couldn’t save your reaction. Try again.');
  }

  /// Held your own comment: Edit or Delete.
  Future<void> _menu(FeedComment m) async {
    HapticFeedback.mediumImpact();
    _focus.unfocus();
    final replies = _list!.where((x) => x.parentId == m.id).length;
    String? picked;
    await showGlassSheet(
      context,
      (sheet) => _CommentMenu(replies: replies, onPick: (v) {
        picked = v;
        Navigator.pop(sheet);
      }),
      over: true,
    );
    if (!mounted || _find(m.id) == null) return;
    if (picked == 'edit') {
      setState(() {
        _replyTo = null;
        _editing = m;
        _text.text = m.text;
      });
      _focus.requestFocus();
    } else if (picked == 'delete') {
      setState(() => _error = null);
      final ok = await widget.feed.deleteComment(widget.postId, m.id);
      if (!mounted) return;
      if (!ok) {
        setState(() => _error = 'Couldn’t delete your comment. Try again.');
        return;
      }
      setState(() => _list = _list!.where((x) => x.id != m.id && x.parentId != m.id).toList());
      // Whatever was being written to it or about it has nowhere to go.
      if (_editing?.id == m.id || _editing?.parentId == m.id || _replyTo?.id == m.id || _replyTo?.parentId == m.id) _done();
    }
  }

  Widget _row(FeedComment m, {bool reply = false}) => _CommentRow(
        m,
        key: m.id == _sentId ? _sent : ValueKey(m.id),
        reply: reply,
        onReact: (r) => _react(m, r),
        onReply: () => _reply(m),
        onMenu: m.mine ? () => _menu(m) : null,
        onWho: () => showReactors(context, widget.feed, widget.postId, commentId: m.id),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final list = _list;
    return GlassSheet(
      step: 'comments',
      footer: _composer(c),
      children: [
        SheetHead('Comments', list == null ? 'Loading…' : (list.isEmpty ? 'Be the first to comment' : '${list.length} on this post')),
        if (_failed)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Couldn’t load the comments.', style: Txt.body(c.sub)),
              LinkBtn(bold: 'Retry', onTap: _load, top: 8, align: Alignment.centerLeft),
            ]),
          )
        else if (list == null)
          const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Center(child: SheetSpinner()))
        else
          for (final m in list.where((m) => m.parentId == null)) ...[
            _row(m),
            ..._replies(list, m),
          ],
      ],
    );
  }

  List<Widget> _replies(List<FeedComment> list, FeedComment parent) {
    final replies = [for (final m in list) if (m.parentId == parent.id) m];
    if (replies.isEmpty) return const [];
    final shown = _open.contains(parent.id);
    final toggle = shown ? 'Hide replies' : (replies.length == 1 ? 'View 1 reply' : 'View ${replies.length} replies');
    return [
      Padding(
        padding: const EdgeInsets.only(left: 48, bottom: 4),
        child: Align(alignment: Alignment.centerLeft, child: _Link(toggle, onTap: () => setState(() => shown ? _open.remove(parent.id) : _open.add(parent.id)))),
      ),
      if (shown)
        for (final m in replies) _row(m, reply: true),
    ];
  }

  Widget _composer(AppTokens c) {
    final what = _editing != null ? 'Editing your comment' : (_replyTo != null ? 'Replying to ${_replyTo!.author}' : null);
    Widget button(String label, Widget child, VoidCallback onTap) => Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          onTap: onTap,
          // Part of the field: pressing it must not count as a tap outside, which would drop the keyboard.
          child: TextFieldTapRegion(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: SizedBox(width: 40, height: 44, child: Center(child: child)))),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_error != null) ErrMsg(_error!, show: true, top: 0),
      if (what != null)
        Row(children: [
          const SizedBox(width: 6),
          Expanded(child: Text(what, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.sub(c.sub, w: w600))),
          button('Cancel', Text('✕', style: Txt.body(c.sub)), () {
            if (_editing != null) _text.clear();
            setState(() => _replyTo = _editing = null);
          }),
        ]),
      GlassField(
        controller: _text,
        focusNode: _focus,
        hint: _replyTo != null ? 'Write a reply' : 'Write a comment',
        mb: 0,
        keyboard: TextInputType.multiline,
        onSubmit: _send,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          button('Emoji', const Text('🙂', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 20)), () {
            if (!_picker) _focus.unfocus();
            setState(() => _picker = !_picker);
          }),
          button(_editing != null ? 'Save comment' : 'Send comment', _sending ? const SheetSpinner() : AppIcon('send', color: c.primaryInk), _send),
        ]),
      ),
      if (_picker)
        SizedBox(
          height: 168,
          child: GridView.extent(
            maxCrossAxisExtent: 48,
            padding: const EdgeInsets.only(top: 8),
            children: [
              for (final e in _emojis)
                TextFieldTapRegion(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _insert(e),
                    child: Semantics(button: true, child: Center(child: Text(e, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 26)))),
                  ),
                ),
            ],
          ),
        ),
    ]);
  }

  /// At the cursor, or at the end if the field never had one.
  void _insert(String emoji) {
    final v = _text.value;
    final at = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    _text.value = TextEditingValue(text: v.text.replaceRange(at.start, at.end, emoji), selection: TextSelection.collapsed(offset: at.start + emoji.length));
  }
}

/// A word to tap under a comment.
class _Link extends StatelessWidget {
  const _Link(this.text, {required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        excludeSemantics: true,
        label: text,
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36, minWidth: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Center(widthFactor: 1, heightFactor: 1, child: Text(text, style: Txt.sub(context.tokens.sub, w: w700))),
            ),
          ),
        ),
      );
}

class _CommentRow extends StatelessWidget {
  const _CommentRow(this.m, {super.key, required this.reply, required this.onReact, required this.onReply, required this.onMenu, required this.onWho});
  final FeedComment m;
  final bool reply;
  final ValueChanged<Reaction?> onReact;
  final VoidCallback onReply, onWho;

  /// Null for someone else's comment.
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final mine = m.reactions.mine;
    return Padding(
      padding: EdgeInsets.only(left: reply ? 48 : 0, bottom: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Orb(size: reply ? 28 : 36, child: Text((m.author.isEmpty ? '?' : m.author.substring(0, 1)).toUpperCase(), style: ts(reply ? 12 : 14, w: w700, c: c.ink, ls: 0))),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GestureDetector(
              onLongPress: onMenu,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
                decoration: BoxDecoration(color: c.ink.withValues(alpha: .07), borderRadius: BorderRadius.circular(18)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.author, style: Txt.sub(c.ink, w: w700)),
                  const SizedBox(height: 2),
                  Text(m.text, style: Txt.body(c.ink)),
                ]),
              ),
            ),
            Row(children: [
              Expanded(
                child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 2, children: [
                  Padding(padding: const EdgeInsets.only(left: 6, right: 4), child: Text('${shortTime(m.at, DateTime.now())}${m.edited ? ' · Edited' : ''}', style: Txt.sub(c.sub))),
                  ReactTarget(
                    mine: mine,
                    onPick: onReact,
                    child: Semantics(
                      button: true,
                      toggled: mine != null,
                      label: 'Reaction on comment: ${mine?.label ?? 'Like'}',
                      hint: 'Hold for more reactions',
                      excludeSemantics: true,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 36, minWidth: 36),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Center(widthFactor: 1, heightFactor: 1, child: Text(mine?.label ?? 'Like', style: Txt.sub(mine == null ? c.sub : reactionInk(mine, c), w: w700))),
                        ),
                      ),
                    ),
                  ),
                  _Link('Reply', onTap: onReply),
                ]),
              ),
              if (m.reactions.total > 0)
                Semantics(
                  button: true,
                  label: 'Comment reactions: ${m.reactions.total}',
                  excludeSemantics: true,
                  onTap: onWho,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onWho,
                    child: SizedBox(
                      height: 36,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        ReactionStack(m.reactions, size: 20),
                        const SizedBox(width: 4),
                        Text('${m.reactions.total}', style: Txt.sub(c.sub, w: w600)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// Edit or Delete your own comment; Delete asks once more.
class _CommentMenu extends StatefulWidget {
  const _CommentMenu({required this.replies, required this.onPick});
  final int replies;
  final ValueChanged<String> onPick;

  @override
  State<_CommentMenu> createState() => _CommentMenuState();
}

class _CommentMenuState extends State<_CommentMenu> {
  bool _confirm = false;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    Widget item(String label, Color ink, VoidCallback onTap) => Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          onTap: onTap,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Align(alignment: Alignment.centerLeft, child: Text(label, style: Txt.body(ink, w: w700))),
            ),
          ),
        );
    final n = widget.replies;
    return GlassSheet(
      step: _confirm,
      children: _confirm
          ? [
              SheetHead('Delete this comment?', n == 0 ? 'This can’t be undone.' : '${n == 1 ? 'Its reply goes' : 'Its $n replies go'} too. This can’t be undone.'),
              item('Delete', c.danger, () => widget.onPick('delete')),
              item('Cancel', c.ink, () => setState(() => _confirm = false)),
            ]
          : [
              const SheetHead('Your comment', 'Edit it or remove it.'),
              item('Edit', c.ink, () => widget.onPick('edit')),
              item('Delete', c.danger, () => setState(() => _confirm = true)),
            ],
    );
  }
}

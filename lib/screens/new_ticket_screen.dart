import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/css.dart';
import '../core/photo_picker.dart';
import '../core/styles.dart';
import '../tenant/helpdesk.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/layouts.dart';
import '../widgets/pressable.dart';
import '../widgets/sheet.dart';
import 'helpdesk_screen.dart' show helpdeskSoon;

/// The longest subject.
const maxSubject = 120;

/// `/helpdesk/new` — raise a ticket. What the server lists (types, categories, priorities) is what can be chosen; the
/// building and account come with the session and the channel is always "Mobile App", so none of them is asked.
class NewTicketScreen extends StatefulWidget {
  const NewTicketScreen({super.key});

  @override
  State<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends State<NewTicketScreen> {
  final _type = TextEditingController(), _category = TextEditingController(), _priority = TextEditingController();
  final _subject = TextEditingController(), _description = TextEditingController();
  final _photos = <String>[];
  final _kType = GlobalKey(), _kCategory = GlobalKey(), _kPriority = GlobalKey(), _kSubject = GlobalKey(), _kDescription = GlobalKey();
  DateTime? _date;
  bool _tried = false, _submitting = false, _done = false;

  @override
  void initState() {
    super.initState();
    // After the first frame: loading tells the app's listeners, which must not happen while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).helpdesk.loadMasters().ignore();
    });
  }

  @override
  void dispose() {
    for (final c in [_type, _category, _priority, _subject, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Something typed or chosen that leaving would lose.
  bool get _dirty => !_done && (_photos.isNotEmpty || _date != null || [_type, _category, _priority, _subject, _description].any((c) => c.text.trim().isNotEmpty));

  TicketOption? _chosen(List<TicketOption>? from, TextEditingController c) => from?.where((o) => o.label == c.text).firstOrNull;

  Future<void> _askDiscard() async {
    var leave = false;
    await showGlassSheet(context, (ctx) => GlassSheet(step: 'discard', children: [
      const SheetHead('Discard ticket?', 'What you wrote and the photos you added will be lost.'),
      PrimaryBtn('Keep editing', onTap: () => Navigator.pop(ctx)),
      LinkBtn(bold: 'Discard', top: 14, onTap: () {
        leave = true;
        Navigator.pop(ctx);
      }),
    ]));
    if (leave && mounted) goBack(context);
  }

  Future<void> _addPhoto() async {
    final s = AppScope.of(context);
    PhotoFrom? from;
    await showGlassSheet(context, (ctx) => GlassSheet(step: 'photo', children: [
      const SheetHead('Add a photo', 'Up to $maxTicketPhotos photos.'),
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: ItemCard(leading: const Ico('camera'), title: 'Take a photo', onTap: () {
          from = PhotoFrom.camera;
          Navigator.pop(ctx);
        }),
      ),
      ItemCard(leading: const Ico('image'), title: 'Choose from gallery', onTap: () {
        from = PhotoFrom.gallery;
        Navigator.pop(ctx);
      }),
    ]));
    final f = from;
    if (f == null || !mounted) return;
    final room = maxTicketPhotos - _photos.length;
    try {
      final got = await s.photos.pick(f, max: room);
      if (!mounted) return;
      setState(() => _photos.addAll([for (final p in got) if (!_photos.contains(p)) p].take(room)));
    } catch (_) {
      s.toast(f == PhotoFrom.camera ? 'Couldn’t open the camera' : 'Couldn’t open your photos');
    }
  }

  Future<void> _pickDate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final today = DateUtils.dateOnly(DateTime.now());
    final c = context.tokens;
    final d = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      // The society's colours, not Material's default purple.
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(primary: c.control, onPrimary: c.onControl),
          textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: c.controlInk)), // Cancel and OK stay readable on the dark sheet
        ),
        child: child!,
      ),
    );
    if (d != null && mounted) setState(() => _date = d);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final s = AppScope.of(context), h = s.helpdesk;
    setState(() => _tried = true);
    final m = h.masters;
    final type = _chosen(m?.types, _type), category = _chosen(m == null || type == null ? null : m.categoriesOf(type.id), _category), priority = _chosen(m?.priorities, _priority);
    final subject = _subject.text.trim(), description = _description.text.trim();
    final bad = [
      if (type == null) _kType,
      if (category == null) _kCategory,
      if (priority == null) _kPriority,
      if (subject.isEmpty) _kSubject,
      if (description.isEmpty) _kDescription,
    ];
    if (bad.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final at = bad.first.currentContext;
        if (at != null) Scrollable.ensureVisible(at, alignment: .15, duration: const Duration(milliseconds: 250), curve: Ease.css);
      });
      return;
    }
    setState(() => _submitting = true);
    try {
      final made = await h.create(NewTicket(type: type!, category: category!, priority: priority!, subject: subject, description: description, photos: [..._photos], preferredDate: _date));
      if (!mounted) return;
      setState(() => _done = true); // it is registered: leaving now loses nothing
      await showGlassSheet(context, (ctx) => GlassSheet(step: 'done', children: [
        SheetHead('Ticket submitted', made.reference.isEmpty ? 'We’ve registered your request.' : 'Your ticket reference is ${made.reference}. We’ve registered your request.'),
        PrimaryBtn('Done', onTap: () => Navigator.pop(ctx)),
      ]));
      if (mounted) goBack(context);
    } catch (_) {
      s.toast('We couldn’t submit your ticket. Please try again.');
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), h = s.helpdesk;
    if (h.soon) return const InnerPage(title: 'New ticket', sub: 'Tell us what you need help with', refreshable: false, children: [helpdeskSoon]);
    return ListenableBuilder(
      listenable: Listenable.merge([h, _type, _category, _priority, _subject, _description]),
      builder: (context, _) {
        final c = context.tokens;
        final m = h.masters;
        final type = _chosen(m?.types, _type);
        final categories = m == null || type == null ? const <TicketOption>[] : m.categoriesOf(type.id);
        bool missing(TextEditingController t) => _tried && t.text.trim().isEmpty;
        return PopScope(
          canPop: !_dirty,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _askDiscard();
          },
          child: InnerPage(
            title: 'New ticket',
            sub: 'Tell us what you need help with',
            refreshable: false,
            onBack: _dirty ? _askDiscard : null,
            footer: PrimaryBtn(_submitting ? 'Submitting…' : 'Submit ticket', disabled: _submitting, onTap: _submit),
            children: [
              const Sec('01 · Request details', top: 0),
              KeyedSubtree(
                key: _kType,
                child: _Choice(
                  label: 'Ticket type *',
                  title: 'Ticket type',
                  icon: 'chat',
                  controller: _type,
                  options: m == null ? null : [for (final o in m.types) o.label],
                  loading: h.mastersLoading,
                  problem: h.mastersErr,
                  onRetry: () => h.loadMasters(retry: true),
                  err: missing(_type),
                  errText: 'Choose a ticket type',
                  onChanged: _category.clear, // a category belongs to one type
                ),
              ),
              KeyedSubtree(
                key: _kCategory,
                child: _Choice(
                  label: 'Category *',
                  title: 'Category',
                  icon: 'tool',
                  controller: _category,
                  options: m == null ? null : [for (final o in categories) o.label],
                  loading: h.mastersLoading,
                  problem: h.mastersErr ?? (m != null && type != null && categories.isEmpty ? 'No categories for this type' : null),
                  onRetry: h.mastersErr == null ? null : () => h.loadMasters(retry: true),
                  enabled: type != null,
                  err: missing(_category),
                  errText: type == null ? 'Choose a ticket type first' : 'Choose a category',
                ),
              ),
              KeyedSubtree(
                key: _kPriority,
                child: _Choice(
                  label: 'Priority *',
                  title: 'Priority',
                  icon: 'warn',
                  controller: _priority,
                  options: m == null ? null : [for (final o in m.priorities) o.label],
                  loading: h.mastersLoading,
                  problem: h.mastersErr,
                  onRetry: () => h.loadMasters(retry: true),
                  err: missing(_priority),
                  errText: 'Choose a priority',
                ),
              ),
              KeyedSubtree(
                key: _kSubject,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const FieldLabel('Subject *'),
                  GlassField(
                    controller: _subject,
                    icon: 'hash',
                    hint: 'A short summary',
                    err: missing(_subject),
                    formatters: [LengthLimitingTextInputFormatter(maxSubject)],
                    trailing: Text('${_subject.text.length}/$maxSubject', style: Txt.sub(c.muted)),
                  ),
                  ErrMsg('Enter a subject', show: missing(_subject)),
                ]),
              ),
              KeyedSubtree(
                key: _kDescription,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const FieldLabel('Describe your request *'),
                  GlassField(controller: _description, hint: 'What happened, where and since when', textarea: true, err: missing(_description), mb: 8),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text('Be as descriptive as possible so we can help faster.', style: Txt.sub(c.sub))),
                  SizedBox(height: missing(_description) ? 8 : 20),
                  ErrMsg('Describe your request', show: missing(_description), top: 0),
                ]),
              ),
              _Photos(paths: _photos, onAdd: _addPhoto, onRemove: (p) => setState(() => _photos.remove(p))),
              const Sec('02 · Follow-up'),
              const FieldLabel('Preferred resolution date', optional: true),
              _DateField(date: _date, onTap: _pickDate, onClear: () => setState(() => _date = null)),
              const FieldLabel('Escalation level'),
              FieldShell(focused: false, err: false, child: Row(children: [AppIcon('lock', color: c.muted), const SizedBox(width: 12), Text('L1 · Initial support', style: Txt.body(c.sub))])),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 22),
                child: Text('New tickets are automatically registered at Level 1.', style: Txt.sub(c.sub)),
              ),
              Glass(
                padding: const EdgeInsets.all(16),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  AppIcon('info', color: c.controlInk),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Your ticket will be linked to your current building and account automatically.', style: Txt.sub(c.sub, w: w600))),
                ]),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A list the server owns, as a field: loading, a failure with Retry ("Couldn't load options"), or the choices.
class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.title, required this.icon, required this.controller, required this.options, required this.loading, required this.problem, required this.err, required this.errText, this.onRetry, this.onChanged, this.enabled = true});
  final String label, title, icon, errText;
  final TextEditingController controller;
  final List<String>? options;
  final bool loading, err, enabled;
  final String? problem;
  final VoidCallback? onRetry, onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final opts = options;
    final Widget field;
    if (problem != null || loading || opts == null) {
      final failed = problem != null;
      field = Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: FieldShell(
          focused: false,
          err: failed,
          child: Row(children: [
            AppIcon(icon, color: c.muted),
            const SizedBox(width: 12),
            Expanded(child: Text(failed ? problem! : 'Loading options…', maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.body(failed ? c.danger : c.placeholder))),
            if (failed && onRetry != null)
              Pressable(onTap: onRetry, label: 'Retry', child: Padding(padding: const EdgeInsets.only(left: 12), child: Text('Retry', style: Txt.body(c.controlInk, w: w700)))),
          ]),
        ),
      );
    } else {
      final select = SelectField(controller: controller, options: opts, title: title, icon: icon, err: err, onChanged: onChanged);
      field = enabled ? select : Opacity(opacity: .55, child: IgnorePointer(child: select));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FieldLabel(label),
      field,
      ErrMsg(errText, show: err && problem == null && !loading),
    ]);
  }
}

class _DateField extends StatelessWidget {
  const _DateField({required this.date, required this.onTap, required this.onClear});
  final DateTime? date;
  final VoidCallback onTap, onClear;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final d = date;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Semantics(
        button: true,
        label: 'Preferred resolution date',
        value: d == null ? 'Not set' : ticketDate(d),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: FieldShell(
            focused: false,
            err: false,
            child: Row(children: [
              AppIcon('cal', color: c.muted),
              const SizedBox(width: 12),
              Expanded(child: Text(d == null ? 'Choose a date' : ticketDate(d), style: Txt.body(d == null ? c.placeholder : c.sub))),
              if (d != null)
                Semantics(
                  button: true,
                  label: 'Clear date',
                  excludeSemantics: true,
                  child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onClear, child: SizedBox(width: 44, height: 44, child: Center(child: AppIcon('close', color: c.muted)))),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The ticket's photos: a preview with a remove button each, and a tile to add one until there are [maxTicketPhotos].
class _Photos extends StatelessWidget {
  const _Photos({required this.paths, required this.onAdd, required this.onRemove});
  final List<String> paths;
  final VoidCallback onAdd;
  final void Function(String path) onRemove;

  static const _size = 84.0;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FieldLabel('Photos (${paths.length} of $maxTicketPhotos)', optional: true),
      Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Wrap(spacing: 12, runSpacing: 12, children: [
          for (final p in paths)
            SizedBox(
              width: _size,
              height: _size,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.file(File(p), fit: BoxFit.cover, cacheWidth: 300, errorBuilder: (_, _, _) => ColoredBox(color: c.glassBorder, child: Center(child: AppIcon('imgx', color: c.muted)))),
                  ),
                ),
                Positioned(
                  top: -8,
                  right: -8,
                  child: Pressable(
                    onTap: () => onRemove(p),
                    label: 'Remove photo',
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Align(
                        alignment: Alignment.topRight,
                        child: CssBox(radius: 999, width: 26, height: 26, color: c.base, border: c.glassBorder, child: Center(child: AppIcon('close', size: 14, color: c.ink))),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          if (paths.length < maxTicketPhotos)
            Pressable(
              onTap: onAdd,
              label: 'Add photo',
              child: Glass(radius: 18, width: _size, height: _size, child: Center(child: AppIcon('camera', size: 26, color: c.controlInk))),
            ),
        ]),
      ),
    ]);
  }
}

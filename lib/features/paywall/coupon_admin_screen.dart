import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import 'coupon_screen.dart' show UpperCaseTextFormatter;
import 'coupon_status.dart' show formatTrialDate;
import 'own_coupon.dart';

/// Buat dan hentikan kod kupon. Pelayan yang menentukan siapa pentadbir.
class CouponAdminScreen extends ConsumerStatefulWidget {
  const CouponAdminScreen({super.key});
  @override
  ConsumerState<CouponAdminScreen> createState() => _CouponAdminState();
}

class _CouponAdminState extends ConsumerState<CouponAdminScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController(), _note = TextEditingController();
  final _days = TextEditingController(text: '30');
  final _max = TextEditingController(text: '100');
  String _plan = 'pro';
  DateTime? _until;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_code, _note, _days, _max]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work, String done) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    String key;
    try {
      await work();
      key = done;
    } catch (_) {
      key = 'couponAdminFailed';
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l.t(key))));
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await _run(() async {
      await ref.read(couponCodesProvider.notifier).put(
            code: _code.text,
            plan: _plan,
            days: int.parse(_days.text),
            max: int.parse(_max.text),
            until: _until,
            note: _note.text.trim(),
          );
      _code.clear();
      _note.clear();
    }, 'couponAdminSaved');
  }

  Future<void> _pickUntil() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
      initialDate: _until ?? now.add(const Duration(days: 30)),
    );
    if (day == null || !mounted) return;
    // Hingga hujung hari itu, bukan permulaannya.
    setState(() => _until = DateTime(day.year, day.month, day.day, 23, 59, 59));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final codes = ref.watch(couponCodesProvider);
    final existing = codes.valueOrNull ?? const <CouponCode>[];
    return Scaffold(
      appBar: AppBar(title: Text(l.t('couponAdminTitle'))),
      body: ListView(
        key: const Key('coupon-admin'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('coupon-admin-code'),
                  controller: _code,
                  maxLength: 40,
                  autocorrect: false,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9_-]')),
                    UpperCaseTextFormatter(),
                  ],
                  decoration: InputDecoration(
                    labelText: l.t('couponAdminCode'),
                    helperText: l.t('couponAdminCodeHelp'),
                    helperMaxLines: 3,
                  ),
                  validator: (v) =>
                      (v ?? '').length < 3 ? l.t('couponAdminCodeHelp') : null,
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'plus', label: Text(l.t('planPlus'))),
                    ButtonSegment(value: 'pro', label: Text(l.t('planPro'))),
                  ],
                  selected: {_plan},
                  onSelectionChanged: (v) => setState(() => _plan = v.first),
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _number(l, _days, 'couponAdminDays', 365),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _number(l, _max, 'couponAdminMax', 100000),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_outlined),
                  title: Text(l.t('couponAdminUntil')),
                  subtitle: Text(
                    _until == null
                        ? l.t('couponAdminNoUntil')
                        : formatTrialDate(_until!),
                  ),
                  trailing: _until == null
                      ? const Icon(Icons.chevron_right)
                      : IconButton(
                          tooltip: l.t('couponAdminNoUntil'),
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() => _until = null),
                        ),
                  onTap: () => unawaited(_pickUntil()),
                ),
                TextField(
                  controller: _note,
                  maxLength: 100,
                  decoration:
                      InputDecoration(labelText: l.t('couponAdminNote')),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  key: const Key('coupon-admin-save'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: _busy ? null : () => unawaited(_save()),
                  child: Text(l.t('couponAdminSave')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            l.t('couponAdminAll'),
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (codes.isLoading) const LinearProgressIndicator(),
          if (codes.hasError && !codes.isLoading) ...[
            const SizedBox(height: 8),
            Text(l.t('couponAdminUnread')),
            TextButton(
              onPressed: () => ref.invalidate(couponCodesProvider),
              child: Text(l.t('retry')),
            ),
          ] else if (existing.isEmpty && !codes.isLoading) ...[
            const SizedBox(height: 8),
            Text(l.t('couponAdminNone')),
          ],
          for (final c in existing) _row(l, theme, c),
        ],
      ),
    );
  }

  Widget _number(
    AppLocalizations l,
    TextEditingController controller,
    String label,
    int most,
  ) =>
      TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(6),
        ],
        decoration: InputDecoration(labelText: l.t(label), errorMaxLines: 3),
        validator: (v) {
          final n = int.tryParse(v ?? '') ?? 0;
          return n < 1 || n > most
              ? l.t('couponAdminRange').replaceAll('{n}', '$most')
              : null;
        },
      );

  Widget _row(AppLocalizations l, ThemeData theme, CouponCode c) => Card(
        key: ValueKey('coupon-${c.code}'),
        margin: const EdgeInsets.only(top: 12),
        child: SwitchListTile(
          value: c.active,
          onChanged: _busy
              ? null
              : (on) => unawaited(
                    _run(
                      () => ref
                          .read(couponCodesProvider.notifier)
                          .turn(c, on: on),
                      on ? 'couponAdminOn' : 'couponAdminOff',
                    ),
                  ),
          title: Text(
            c.code,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(
            [
              l
                  .t('couponAdminRow')
                  .replaceAll(
                    '{plan}',
                    l.t(c.plan == 'plus' ? 'planPlus' : 'planPro'),
                  )
                  .replaceAll('{days}', '${c.days}')
                  .replaceAll('{uses}', '${c.uses}')
                  .replaceAll('{max}', '${c.max}')
                  .replaceAll('{now}', '${c.running}'),
              if (c.until case final until?)
                '${l.t('couponAdminUntil')}: ${formatTrialDate(until)}',
              if (c.note.isNotEmpty) c.note,
            ].join('\n'),
            style: TextStyle(color: context.mm.onCardMuted),
          ),
        ),
      );
}

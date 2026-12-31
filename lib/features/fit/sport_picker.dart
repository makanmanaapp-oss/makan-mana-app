import 'package:flutter/material.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../coach/foods.dart' show foodSearchKey;
import 'fit_sheet_parts.dart';
import 'sport_mood_display.dart';
import 'sport_moods_data.dart';

const _languages = [Locale('ms'), Locale('en')];

/// Sukan yang namanya sepadan dengan carian, dalam bahasa pengguna, bahasa
/// Melayu atau Inggeris. Carian kosong memulangkan semuanya.
List<SportMood> findSports(AppLocalizations l, String query) {
  final words = foodSearchKey(query).split(' ')..remove('');
  if (words.isEmpty) return kSportMoods;
  return [
    for (final m in kSportMoods)
      if (foodSearchKey([
        l.t(m.titleKey),
        for (final code in _languages) AppLocalizations(code).t(m.titleKey),
        m.canonicalName,
        resolveSportMoodCategoryLabel(l, m.category),
      ].join(' '))
          case final text when words.every(text.contains))
        m
  ];
}

/// Medan carian sukan dengan butang padam.
class SportSearchField extends StatefulWidget {
  const SportSearchField({super.key, required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  State<SportSearchField> createState() => _SportSearchFieldState();
}

class _SportSearchFieldState extends State<SportSearchField> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _changed() {
    setState(() {});
    widget.onChanged(_text.text);
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _text,
        onChanged: (_) => _changed(),
        textInputAction: TextInputAction.search,
        decoration: sheetDecoration(
                context, AppLocalizations.of(context).t('sportSearchHint'),
                icon: Icons.search)
            .copyWith(
          suffixIcon: _text.text.isEmpty
              ? null
              : IconButton(
                  tooltip:
                      MaterialLocalizations.of(context).deleteButtonTooltip,
                  onPressed: () {
                    _text.clear();
                    _changed();
                  },
                  icon: const Icon(Icons.close, size: 20),
                ),
        ),
      );
}

/// Buka senarai sukan; null jika ditutup tanpa memilih.
Future<String?> pickSport(BuildContext context, String? current) =>
    showFitSheet<String>(context, _SportPicker(current));

/// Sukan yang dipilih; ketik untuk menukar.
class SportButton extends StatelessWidget {
  const SportButton({super.key, required this.sport, required this.onTap});

  final SportMood? sport;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: mm.border),
          ),
          child: Row(
            children: [
              Icon(sport?.icon ?? Icons.sports_outlined,
                  size: 22, color: AppColors.primaryRed),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                    sport == null
                        ? l.t('smPickSport')
                        : resolveSportMoodTitle(l, moodId: sport!.id),
                    style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: mm.onCard)),
              ),
              Icon(Icons.expand_more, color: mm.iconMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _SportPicker extends StatefulWidget {
  const _SportPicker(this.selected);

  final String? selected;

  @override
  State<_SportPicker> createState() => _SportPickerState();
}

class _SportPickerState extends State<_SportPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final found = findSports(l, _query);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          SheetTitle(l.t('smPickSport')),
          const SizedBox(height: 6),
          Text(l.t('smPickNote'),
              style:
                  TextStyle(fontSize: 13, height: 1.4, color: mm.onCardMuted)),
          const SizedBox(height: 12),
          SportSearchField(onChanged: (q) => setState(() => _query = q)),
          if (found.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Text(l.t('sportSearchNone'),
                  style: TextStyle(
                      fontSize: 13.5, height: 1.4, color: mm.onCardMuted)),
            ),
          for (final category in SportMoodCategories.order)
            if ([
              for (final m in found)
                if (m.category == category) m
            ]
                case final sports when sports.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 4),
                child: Semantics(
                  header: true,
                  child: Text(resolveSportMoodCategoryLabel(l, category),
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: mm.onCardMuted)),
                ),
              ),
              for (final m in sports)
                Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    minTileHeight: 48,
                    selected: m.id == widget.selected,
                    selectedColor: AppColors.primaryRed,
                    leading: Icon(m.icon, size: 22),
                    title: Text(resolveSportMoodTitle(l, moodId: m.id),
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                    trailing: m.id == widget.selected
                        ? const Icon(Icons.check, size: 20)
                        : null,
                    onTap: () => Navigator.of(context).pop(m.id),
                  ),
                ),
            ],
        ],
      ),
    );
  }
}

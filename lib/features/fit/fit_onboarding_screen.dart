import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/events/event_types.dart';
import '../../core/providers.dart';
import '../../core/providers/makanmana_user_context_provider.dart';
import '../../core/widgets/app_states.dart';
import '../coach/coach_text.dart';
import '../coach/dish_card.dart';
import 'fit_models.dart';
import 'fit_profile_validation.dart';
import 'fit_providers.dart';
import 'sport_mood_display.dart';
import 'sport_moods_data.dart';
import 'workout_engine.dart';
import 'workout_moves.dart';

/// Borang profil Fit. Profil sedia ada dibaca DAHULU: borang yang terbuka
/// sebelum bacaan siap akan menyimpan nilai kosong di atas data pengguna.
class FitOnboardingScreen extends ConsumerWidget {
  const FitOnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final profile = ref.watch(fitProfileProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.t('fitSetupTitle'))),
      body: profile.hasValue
          ? _SetupForm(initial: profile.value)
          : profile.hasError
              ? AppErrorState(
                  message: l.t('sectionLoadFailed'),
                  retryLabel: l.t('retryAction'),
                  onRetry: () => ref.invalidate(fitProfileProvider),
                )
              : const Center(child: CircularProgressIndicator()),
    );
  }
}

class _SetupForm extends ConsumerStatefulWidget {
  const _SetupForm({required this.initial});

  /// null = pengguna baharu.
  final FitnessProfile? initial;

  @override
  ConsumerState<_SetupForm> createState() => _SetupFormState();
}

class _SetupFormState extends ConsumerState<_SetupForm> {
  final _height = TextEditingController();
  final _weight = TextEditingController();
  final _age = TextEditingController();
  final _target = TextEditingController();
  final _budgetMin = TextEditingController(text: '8');
  final _budgetMax = TextEditingController(text: '20');
  final _steps = TextEditingController(text: '8000');
  final _scroll = ScrollController();
  String? _gender;
  String _goal = 'healthyLifestyle';
  String _level = 'beginner';
  String _mood = 'homeWorkout';
  int _duration = 30;
  Set<int> _days = {1, 3, 5};
  Set<String> _access = {}, _injuries = {}, _conditions = {};
  bool _tried = false;

  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    if (p == null) return;
    _height.text = _plain(p.heightCm);
    _weight.text = _plain(p.weightKg);
    _age.text = '${p.age}';
    _target.text = p.targetWeightKg == null ? '' : _plain(p.targetWeightKg!);
    _budgetMin.text = '${p.budgetMin}';
    _budgetMax.text = '${p.budgetMax}';
    _steps.text = '${p.stepTarget}';
    _gender = p.gender;
    _goal = p.mainGoal;
    _level = p.fitnessLevel;
    _mood = p.selectedSportMood ?? _mood;
    _duration = p.sessionDurationMinutes;
    _days = trainingWeekdays(p);
    _access = p.trainingAccess.toSet();
    _injuries = p.injuries.toSet();
    _conditions = p.medicalConditions.toSet();
  }

  @override
  void dispose() {
    for (final c in [
      _height, _weight, _age, _target, _budgetMin, _budgetMax, _steps, //
    ]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  static String _plain(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

  static String _dot(TextEditingController c) =>
      c.text.trim().replaceAll(',', '.');

  Map<FitProfileField, String> get _errors =>
      validateFitProfileInput(FitProfileInput(
        heightText: _dot(_height),
        weightText: _dot(_weight),
        ageText: _dot(_age),
        targetWeightText: _dot(_target),
        trainingDays: _days.length,
        sessionDurationMinutes: _duration,
        stepTargetText: _dot(_steps),
      )).errors;

  bool get _budgetOk {
    final min = int.tryParse(_budgetMin.text.trim());
    final max = int.tryParse(_budgetMax.text.trim());
    return min != null && max != null && min >= 0 && max >= min && max <= 1000;
  }

  void _save() {
    final l = AppLocalizations.of(context);
    setState(() => _tried = true);
    if (_errors.isNotEmpty || _gender == null || !_budgetOk) {
      // Ralat ditunjuk di sebelah medannya; bawa pengguna ke atas dan
      // beritahu bahawa belum disimpan.
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.t('fitFixFields'))));
      if (_gender == null ||
          _errors.keys.any(const {
            FitProfileField.height,
            FitProfileField.weight,
            FitProfileField.age,
            FitProfileField.targetWeight,
          }.contains)) {
        _scroll.animateTo(0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut);
      }
      return;
    }
    final height = double.parse(_dot(_height));
    final weight = double.parse(_dot(_weight));
    final age = double.parse(_dot(_age)).round();
    final base = widget.initial ??
        FitnessProfile(
          heightCm: height,
          weightKg: weight,
          age: age,
          gender: _gender!,
          mainGoal: _goal,
          fitnessLevel: _level,
        );
    final profile = base.copyWith(
      heightCm: height,
      weightKg: weight,
      age: age,
      gender: _gender,
      mainGoal: _goal,
      fitnessLevel: _level,
      targetWeightKg: () => double.tryParse(_dot(_target)),
      trainingAccess: _access.toList(),
      injuries: _injuries.toList(),
      medicalConditions: [
        for (final c in _conditions)
          if (c != 'pregnancy' || _gender == 'female') c
      ],
      trainingDaysPerWeek: _days.length,
      preferredTrainingDays: [
        for (final d in _days.toList()..sort()) kTrainingDays[d - 1]
      ],
      sessionDurationMinutes: _duration,
      budgetMin: int.parse(_budgetMin.text.trim()),
      budgetMax: int.parse(_budgetMax.text.trim()),
      stepTarget: double.parse(_dot(_steps)).round(),
      selectedSportMood: _mood,
    );
    ref.read(fitServiceProvider).saveProfile(profile);
    // Meal Plan dan Food Coach membaca matlamat ini daripada konteks global.
    // Tidak ditunggu: tanpa talian, tulisan itu dihantar kemudian.
    final shared = ref.read(makanManaUserContextProvider.notifier);
    unawaited(shared.updateFitGoal(profile.mainGoal).catchError((_) {}));
    unawaited(shared.updateSportMood(_mood).catchError((_) {}));
    // Nama medan sahaja: tiada berat, kecederaan atau penyakit dalam log.
    ref.read(eventLoggerProvider).logEvent(
      EventType.fitProfileUpdated,
      sourceScreen: 'fit_onboarding',
      metadata: {
        'changedFields': const [
          'fitGoal',
          'fitnessLevel',
          'trainingDays',
          'stepTarget'
        ],
        'fitnessLevel': profile.fitnessLevel,
        'trainingDaysPerWeek': profile.trainingDaysPerWeek,
      },
    );
    context.canPop() ? context.pop() : context.go('/fit/today');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final code = l.locale.languageCode;
    final mood = sportMoodById(_mood);
    final errors = _tried ? _errors : const <FitProfileField, String>{};
    String? error(FitProfileField f) =>
        errors[f] == null ? null : l.t(errors[f]!);
    final budgetError =
        _tried && !_budgetOk ? l.t('fitInvalidBudget') : null;
    final limits = ref.watch(fitFoodLimitsProvider);
    // 5 Jan 2026 ialah hari Isnin.
    String dayName(int weekday) =>
        DateFormat.E(code).format(DateTime(2026, 1, 4 + weekday));

    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        if (widget.initial == null) _IntroCard(l: l),
        _Section(
          title: l.t('fitBodyBasics'),
          children: [
            _pair(
              _field(_height, l.t('fitHeight'), 'cm',
                  error(FitProfileField.height)),
              _field(_weight, l.t('fitWeight'), 'kg',
                  error(FitProfileField.weight)),
            ),
            _pair(
              _field(_age, l.t('fitAge'), '', error(FitProfileField.age)),
              _field(_target, l.t('fitTargetWeight'), 'kg',
                  error(FitProfileField.targetWeight)),
            ),
            _Label(l.t('fitGender'), hint: l.t('fitGenderWhy')),
            _Choices(
              selected: {if (_gender != null) _gender!},
              options: [
                ('female', l.t('fitFemale')),
                ('male', l.t('fitMale')),
              ],
              onTap: (v) => setState(() => _gender = v),
            ),
            if (_tried && _gender == null) _FieldError(l.t('fitNeedGender')),
          ],
        ),
        _Section(
          title: l.t('fitGoalTitle'),
          children: [
            _Choices(
              selected: {_goal},
              options: [
                ('healthyLifestyle', l.t('fitGoalHealthy')),
                ('fatLoss', l.t('fitGoalFatLoss')),
                ('leanBody', l.t('fitGoalLean')),
                ('bodyRecomp', l.t('fitGoalRecomp')),
                ('muscleGain', l.t('fitGoalMuscle')),
                ('sportPerformance', l.t('fitGoalSport')),
              ],
              onTap: (v) => setState(() => _goal = v),
            ),
            const SizedBox(height: 14),
            _Label(l.t('fitLevel')),
            _Choices(
              selected: {_level},
              options: [
                ('beginner', l.t('fitLevelBeginner')),
                ('intermediate', l.t('fitLevelIntermediate')),
                ('advanced', l.t('fitLevelAdvanced')),
                ('athlete', l.t('fitLevelAthlete')),
              ],
              onTap: (v) => setState(() => _level = v),
            ),
          ],
        ),
        _Section(
          title: l.t('fitTrainingPref'),
          children: [
            _Label(l.t('fitWhichDays')),
            _Choices(
              many: true,
              selected: {for (final d in _days) '$d'},
              options: [for (var d = 1; d <= 7; d++) ('$d', dayName(d))],
              onTap: (v) => setState(() => _days = _flip(_days, int.parse(v))),
            ),
            if (_tried && _days.isEmpty) _FieldError(l.t('fitNeedDays')),
            const SizedBox(height: 14),
            _Label(l.t('fitSessionDuration')),
            _Choices(
              selected: {'$_duration'},
              options: [
                for (final m in {20, 30, 45, 60, 90, _duration}.toList()
                  ..sort())
                  ('$m', CoachText('fitMinutes', {'n': m}).of(l))
              ],
              onTap: (v) => setState(() => _duration = int.parse(v)),
            ),
            const SizedBox(height: 14),
            _Label(l.t('fitEquipment'), hint: l.t('fitEquipmentHint')),
            _Choices(
              many: true,
              selected: _access,
              options: [
                ('home', l.t('fitAccessHome')),
                ('dumbbell', l.t('fitAccessDumbbell')),
                ('gym', l.t('fitAccessGym')),
              ],
              onTap: (v) => setState(() => _access = _flip(_access, v)),
            ),
            const SizedBox(height: 6),
            // Material lutsinar: ListTile melukis latar/ink pada Material
            // terdekat; tanpa ini Flutter debug melempar amaran "ink
            // splashes may be invisible" dalam bekas berhias _Section.
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(mood.icon, color: AppColors.primaryRed),
                title: Text(resolveSportMoodTitle(l, moodId: mood.id),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(l.t(mood.purposeKey)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final picked =
                      await context.push<String>('/fit/sport-moods');
                  if (picked != null && mounted) setState(() => _mood = picked);
                },
              ),
            ),
          ],
        ),
        _Section(
          title: l.t('fitHealthTitle'),
          children: [
            _Label(l.t('fitInjuries'), hint: l.t('fitInjuriesHint')),
            _Choices(
              many: true,
              selected: _injuries,
              options: [
                for (final i in kInjuryAreas) (i, l.t('fitInjury_$i'))
              ],
              onTap: (v) => setState(() => _injuries = _flip(_injuries, v)),
            ),
            const SizedBox(height: 14),
            _Label(l.t('fitConditions'), hint: l.t('fitConditionsHint')),
            _Choices(
              many: true,
              selected: _conditions,
              options: [
                for (final c in kHealthConditions)
                  if (c != 'pregnancy' || _gender == 'female')
                    (c, l.t('fitCondition_$c'))
              ],
              onTap: (v) =>
                  setState(() => _conditions = _flip(_conditions, v)),
            ),
            const SizedBox(height: 12),
            CoachNote(icon: Icons.lock_outline, text: l.t('fitHealthPrivate')),
          ],
        ),
        _Section(
          title: l.t('fitTargets'),
          children: [
            _pair(
              _field(_budgetMin, l.t('fitBudgetMin'), 'RM', null,
                  invalid: budgetError != null),
              _field(_budgetMax, l.t('fitBudgetMax'), 'RM', null,
                  invalid: budgetError != null),
            ),
            if (budgetError != null) _FieldError(budgetError),
            _field(_steps, l.t('fitStepTarget'), l.t('fitStepsUnit'),
                error(FitProfileField.stepTarget)),
          ],
        ),
        _Section(
          title: l.t('fitFoodLimits'),
          children: [
            Text(
              limits.allergies.isEmpty
                  ? l.t('fitNoAllergies')
                  : [for (final a in limits.allergies) allergyName(a, code)]
                      .join(', '),
              style: TextStyle(height: 1.4, color: mm.onCard),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => context.push(RoutePaths.editFoodProfile),
                style: TextButton.styleFrom(
                    minimumSize: const Size(48, 44),
                    padding: EdgeInsets.zero),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(l.t('fitEditFoodProfile')),
              ),
            ),
          ],
        ),
        FilledButton(
          onPressed: _save,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primaryRed,
            minimumSize: const Size(0, 52),
          ),
          child: Text(
            l.t('fitSaveProfile'),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }

  static Set<T> _flip<T>(Set<T> set, T value) =>
      set.contains(value) ? ({...set}..remove(value)) : {...set, value};

  Widget _pair(Widget a, Widget b) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: a),
          const SizedBox(width: 10),
          Expanded(child: b),
        ],
      );

  Widget _field(
    TextEditingController c,
    String label,
    String suffix,
    String? error, {
    bool invalid = false,
  }) {
    final side = BorderSide(
        color: invalid ? Theme.of(context).colorScheme.error : context.mm.border);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) {
          if (_tried) setState(() {});
        },
        decoration: InputDecoration(
          labelText: label,
          suffixText: suffix.isEmpty ? null : suffix,
          errorText: error,
          errorMaxLines: 4,
          filled: true,
          fillColor: context.mm.card,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14), borderSide: side),
        ),
      ),
    );
  }
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 10),
        child: Text(text,
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.error)),
      );
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.hint});

  final String text;
  final String? hint;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text,
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: context.mm.onCard)),
            if (hint != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(hint!,
                    style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: context.mm.onCardMuted)),
              ),
          ],
        ),
      );
}

class _IntroCard extends StatelessWidget {
  const _IntroCard({required this.l});

  final AppLocalizations l;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F766E), Color(0xFF15803D)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.monitor_heart_outlined,
              color: Colors.white, size: 32),
          const SizedBox(height: 10),
          Text(
            l.t('fitCoachTitle'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l.t('fitSetupBody'),
            style: const TextStyle(
              color: Colors.white,
              height: 1.4,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.mm.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.mm.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style:
                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

/// Cip pilihan: satu jawapan, atau beberapa jika [many].
class _Choices extends StatelessWidget {
  const _Choices({
    required this.selected,
    required this.options,
    required this.onTap,
    this.many = false,
  });

  final Set<String> selected;
  final List<(String, String)> options;
  final ValueChanged<String> onTap;
  final bool many;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 2,
      children: [
        for (final (id, label) in options)
          many
              ? FilterChip(
                  selected: selected.contains(id),
                  label: Text(label),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  side: BorderSide(color: context.mm.border),
                  onSelected: (_) => onTap(id),
                )
              : ChoiceChip(
                  selected: selected.contains(id),
                  label: Text(label),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  side: BorderSide(color: context.mm.border),
                  onSelected: (_) => onTap(id),
                ),
      ],
    );
  }
}

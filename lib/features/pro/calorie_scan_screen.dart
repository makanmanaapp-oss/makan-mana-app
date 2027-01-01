import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/entitlement/entitlement.dart';
import '../../core/entitlement/plan_tier.dart';
import '../../core/providers.dart';
import '../../core/utils/time_slot_utils.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/mm_icons.dart';
import '../coach/foods.dart';
import '../coach/meal_habits.dart';
import '../fit/fit_log_sheets.dart';
import '../fit/fit_providers.dart';
import '../fit/fit_sheet_parts.dart';
import 'food_eye/food_eye.dart';

/// Imbas makanan (Pro): gambar dikecam dalam telefon, pengguna menanda apa
/// yang dimakan, dan kalori datang daripada senarai makanan MakanMana sendiri.
class CalorieScanScreen extends ConsumerStatefulWidget {
  const CalorieScanScreen({super.key});

  @override
  ConsumerState<CalorieScanScreen> createState() => _CalorieScanScreenState();
}

class _CalorieScanScreenState extends ConsumerState<CalorieScanScreen> {
  Uint8List? _photo;
  FoodLook? _look;
  bool _reading = false, _failed = false, _more = false;
  String _slot = TimeSlotUtils.now();
  final _plate = <String, Portion>{};

  /// Jenis yang dipilih bagi sesuatu tekaan, contohnya nasi lemak berlauk ayam.
  final _kind = <int, Food>{};

  Future<void> _pick(ImageSource source) async {
    try {
      final picked = await ImagePicker()
          .pickImage(source: source, maxWidth: 1280, imageQuality: 85);
      if (picked == null || !mounted) return;
      final photo = await picked.readAsBytes();
      if (!mounted) return;
      _photo = photo;
      _slot = TimeSlotUtils.now();
      await _read();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _read() async {
    final photo = _photo!;
    setState(() {
      _reading = true;
      _failed = _more = false;
      _look = null;
      _plate.clear();
      _kind.clear();
    });
    FoodLook? look;
    try {
      look = await ref.read(foodReaderProvider).read(photo);
    } catch (e) {
      debugPrint('food eye: $e');
    }
    if (!mounted) return;
    setState(() {
      _reading = false;
      _look = look;
      _failed = look == null;
    });
  }

  void _change(Food f, double by) => setState(() {
        final now = _plate[f.id]?.amount;
        final next = now == null ? 1.0 : now + by;
        if (next <= 0) {
          _plate.remove(f.id);
        } else {
          _plate[f.id] = Portion(f, next.clamp(0.5, 6));
        }
      });

  void _swap(Food from, Food to) => setState(() {
        final amount = _plate.remove(from.id)?.amount ?? 1;
        final now = _plate[to.id]?.amount ?? 0;
        _plate[to.id] = Portion(to, (now + amount).clamp(0.5, 6));
      });

  void _save() {
    final service = ref.read(fitServiceProvider);
    final logs = service.logPlate(_plate.values.toList(),
        mealTime: _slot, source: 'photo_scan');
    showLoggedSnack(context, service, logs);
    // Pinggan dikosongkan supaya makanan yang sama tidak direkod dua kali.
    if (logs != null) setState(_plate.clear);
  }

  Future<void> _openList() async {
    final saved =
        await showMealLogSheet(context, ref, start: _plate.values, slot: _slot);
    if (saved && mounted) setState(_plate.clear);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ent = ref.watch(entitlementProvider);
    final bar = AppBar(title: Text(l.t('proScanTitle')));
    if (!ent.canUseFeature(FeatureId.calorieScan)) {
      return Scaffold(
        appBar: bar,
        body: AppLockedPreviewState(
          title: l.t('proScanTitle'),
          message: l.t('proBenefitCalorieScan'),
          ctaLabel: l.t('upgradePro'),
          onUnlock: () => context.push(
            RoutePaths.paywall,
            extra: ent.buildPaywallArgs(
              featureId: FeatureId.calorieScan,
              sourceScreen: 'calorie_scan',
              requiredPlan: PlanTier.pro,
            ),
          ),
        ),
      );
    }
    // Model kekal terbuka selagi skrin ini dibuka.
    ref.watch(foodReaderProvider);
    final look = _look;

    return Scaffold(
      appBar: bar,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          if (_photo == null)
            _intro(l)
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.memory(_photo!,
                  height: 220,
                  width: double.infinity,
                  cacheWidth: 1080,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, __, ___) => _intro(l)),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (final (source, icon, key) in const [
                (ImageSource.camera, Icons.photo_camera_outlined, 'camera'),
                (ImageSource.gallery, Icons.photo_library_outlined, 'gallery'),
              ]) ...[
                if (source == ImageSource.gallery) const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _reading ? null : () => _pick(source),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48)),
                    icon: Icon(icon, size: 20),
                    label: Text(l.t(key)),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),
          if (_reading) ...[
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 10),
            _message(l.t('scanning')),
          ] else if (_failed) ...[
            _message(l.t('scanFailed')),
            const SizedBox(height: 12),
            if (_photo != null)
              FilledButton.icon(
                onPressed: _read,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryRed,
                  minimumSize: const Size(0, 48),
                ),
                icon: const Icon(Icons.refresh, size: 20),
                label: Text(l.t('retry')),
              ),
            const SizedBox(height: 8),
            _listButton(l, 'logBackToList'),
          ] else if (look != null && !look.isFood) ...[
            _message(l.t('scanNoFood')),
            const SizedBox(height: 12),
            _listButton(l, 'logBackToList'),
          ] else if (look != null)
            ..._guesses(l, look),
        ],
      ),
      bottomNavigationBar: _plate.isEmpty
          ? null
          : SafeArea(
              top: false,
              child: PlatePanel(
                items: _plate.values.toList(),
                today: true,
                onRemove: (f) => setState(() => _plate.remove(f.id)),
                onSwap: _swap,
                onSave: _save,
              ),
            ),
    );
  }

  Widget _message(String text) => Semantics(
        liveRegion: true,
        child: Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(height: 1.4, color: context.mm.onCard)),
      );

  Widget _listButton(AppLocalizations l, String key) => OutlinedButton.icon(
        onPressed: _openList,
        style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10)),
        icon: const Icon(Icons.list, size: 20),
        label: Text(l.t(key), textAlign: TextAlign.center),
      );

  Widget _intro(AppLocalizations l) => Container(
        constraints: const BoxConstraints(minHeight: 200),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: context.mm.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: context.mm.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const MmIcon(MmIconType.mealLog,
                size: 52, color: AppColors.fadedText),
            const SizedBox(height: 8),
            Text(l.t('scanIntro'),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 14, height: 1.4, color: context.mm.onCard)),
            const SizedBox(height: 8),
            Text(l.t('scanPrivate'),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 13, height: 1.4, color: context.mm.onCardMuted)),
          ],
        ),
      );

  List<Widget> _guesses(AppLocalizations l, FoodLook look) {
    final mm = context.mm;
    final code = l.locale.languageCode;
    final note = TextStyle(fontSize: 13, height: 1.4, color: mm.onCardMuted);
    return [
      SheetTitle(l.t('scanWhich')),
      const SizedBox(height: 2),
      Text(l.t('scanWhichHint'), style: note),
      const SizedBox(height: 8),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: SheetChoice(
          icon: Icons.schedule,
          tooltip: l.t('logSlotPick'),
          labels: [for (final s in kMealSlots) mealSlotLabel(l, s)],
          value: kMealSlots.indexOf(_slot),
          onChanged: (i) => setState(() => _slot = kMealSlots[i]),
        ),
      ),
      const SizedBox(height: 4),
      for (final (i, kinds) in look.guesses.take(_more ? 10 : 5).indexed) ...[
        if (_kind[i] ?? kinds.first case final food) ...[
          FoodRow(
            key: ValueKey('guess$i'),
            name: food.nameFor(code),
            food: food,
            amount: _plate[food.id]?.amount ?? 0,
            onAdd: () => _change(food, 0.5),
            onLess: () => _change(food, -0.5),
          ),
          if (kinds.length > 1 && _plate.containsKey(food.id))
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final k in kinds)
                    ChoiceChip(
                      label: Text(k.nameFor(code)),
                      selected: k == food,
                      onSelected: (_) {
                        if (k == food) return;
                        _kind[i] = k;
                        _swap(food, k);
                      },
                    ),
                ],
              ),
            ),
        ],
      ],
      if (!_more && look.guesses.length > 5)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => setState(() => _more = true),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            icon: const Icon(Icons.expand_more, size: 20),
            label: Text(l.t('scanMore')),
          ),
        ),
      const SizedBox(height: 10),
      _listButton(l, 'scanWrong'),
      const SizedBox(height: 14),
      Text(l.t('scanEstimateDisclosure'), style: note),
      const SizedBox(height: 6),
      Text(l.t('scanSafetyDisclaimer'), style: note),
    ];
  }
}

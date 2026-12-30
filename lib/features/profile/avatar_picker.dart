import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/widgets/food_avatar.dart';

/// Pilih avatar makanan: rawak, atau reka sendiri. Null jika dibatalkan.
Future<FoodAvatarSpec?> showAvatarPicker(
  BuildContext context, {
  math.Random? random,
}) =>
    showModalBottomSheet<FoodAvatarSpec>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => AvatarPicker(random: random ?? math.Random()),
    );

class AvatarPicker extends StatefulWidget {
  const AvatarPicker({super.key, required this.random});

  final math.Random random;

  @override
  State<AvatarPicker> createState() => _AvatarPickerState();
}

class _AvatarPickerState extends State<AvatarPicker> {
  static const _suggested = 8;

  late FoodAvatarSpec _spec = FoodAvatarSpec.random(widget.random);
  late List<FoodAvatarSpec> _ideas = _fresh();

  /// Lapan cadangan dengan watak yang berlainan.
  List<FoodAvatarSpec> _fresh() {
    final foods = [...AvatarFood.values]..shuffle(widget.random);
    return [
      for (final food in foods.take(_suggested))
        FoodAvatarSpec.random(widget.random).copyWith(food: food),
    ];
  }

  void _use(FoodAvatarSpec spec) {
    HapticFeedback.selectionClick();
    setState(() => _spec = spec);
  }

  void _shuffle() {
    HapticFeedback.lightImpact();
    setState(() {
      var next = FoodAvatarSpec.random(widget.random);
      while (next.food == _spec.food) {
        next = FoodAvatarSpec.random(widget.random);
      }
      _spec = next;
      _ideas = _fresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              children: [
                Text(l.t('avatarPickTitle'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: context.mm.onCard)),
                const SizedBox(height: 14),
                Center(
                  child: Semantics(
                    image: true,
                    label: l.t('avatarFood_${_spec.food.name}'),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutBack,
                      transitionBuilder: (child, animation) => ScaleTransition(
                        scale: Tween(begin: 0.8, end: 1.0).animate(animation),
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                      child: FoodAvatar(
                          key: ValueKey(_spec), spec: _spec, radius: 66),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: FilledButton.tonalIcon(
                    key: const Key('avatar-rawak'),
                    onPressed: _shuffle,
                    icon: const Icon(Icons.shuffle, size: 19),
                    label: Text(l.t('avatarRandom')),
                    style: FilledButton.styleFrom(
                      backgroundColor: context.mm.softFill,
                      foregroundColor: context.mm.onCard,
                      minimumSize: const Size(0, 44),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  children: [for (final idea in _ideas) _choice(l, idea)],
                ),
                const SizedBox(height: 18),
                _row(
                  l.t('avatarFood'),
                  AvatarFood.values.length,
                  (i) => _spec.copyWith(food: AvatarFood.values[i]),
                  (i) => l.t('avatarFood_${AvatarFood.values[i].name}'),
                ),
                _row(l.t('avatarEyes'), AvatarEyes.values.length,
                    (i) => _spec.copyWith(eyes: AvatarEyes.values[i])),
                _row(l.t('avatarMouth'), AvatarMouth.values.length,
                    (i) => _spec.copyWith(mouth: AvatarMouth.values[i])),
                _row(l.t('avatarHat'), AvatarHat.values.length,
                    (i) => _spec.copyWith(hat: AvatarHat.values[i])),
                _row(l.t('avatarColor'), FoodAvatarSpec.backdrops.length,
                    (i) => _spec.copyWith(backdrop: i)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
            child: FilledButton(
              onPressed: () => Navigator.pop(context, _spec),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryRed,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(50),
                textStyle:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              child: Text(l.t('avatarUse')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _choice(AppLocalizations l, FoodAvatarSpec idea,
          {double radius = 40, String? label}) =>
      Semantics(
        button: true,
        selected: idea == _spec,
        label: label ?? l.t('avatarFood_${idea.food.name}'),
        child: InkResponse(
          onTap: () => _use(idea),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color:
                    idea == _spec ? AppColors.primaryRed : Colors.transparent,
                width: 2.5,
              ),
            ),
            child: FittedBox(child: FoodAvatar(spec: idea, radius: radius)),
          ),
        ),
      );

  /// Satu baris pilihan: setiap bulatan menunjukkan avatar sekarang dengan
  /// pilihan itu dipakai.
  Widget _row(String title, int count, FoodAvatarSpec Function(int) option,
      [String Function(int)? label]) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: context.mm.onCardMuted)),
          const SizedBox(height: 6),
          SizedBox(
            height: 62,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: count,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) => SizedBox(
                width: 62,
                child: _choice(l, option(i),
                    label: label?.call(i) ?? '$title ${i + 1}'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

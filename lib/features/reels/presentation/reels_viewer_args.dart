import 'package:shoofha/features/store/domain/store_models.dart';

class ReelsViewerArgs {
  final String title; // مثلا اسم المتجر أو "ريلز"
  final List<StoreReel> reels;
  final int initialIndex;

  const ReelsViewerArgs({
    required this.title,
    required this.reels,
    this.initialIndex = 0,
  });
}

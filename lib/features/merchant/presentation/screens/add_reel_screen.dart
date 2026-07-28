import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'package:shoofha/core/api/reel_api.dart';
import 'package:shoofha/core/api/upload_api.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/core/localization/app_localizations.dart';

/// "Add Reel" screen, redesigned to mirror the new Add Product layout:
/// - Light scaffold with white AppBar.
/// - Big video-pickup card up top with a gradient placeholder.
/// - Section cards with icon-led headers.
/// - Sticky publish bar at the bottom.
class AddReelScreen extends StatefulWidget {
  const AddReelScreen({super.key});

  @override
  State<AddReelScreen> createState() => _AddReelScreenState();
}

class _AddReelScreenState extends State<AddReelScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _subtitleCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();
  bool _publishing = false;
  XFile? _pickedVideo;
  VideoPlayerController? _previewController;

  late final AnimationController _fadeCtrl;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _fadeCtrl.forward();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _urlCtrl.dispose();
    _previewController?.dispose();
    super.dispose();
  }

  Future<void> _pickVideo() async {
    HapticFeedback.lightImpact();
    final picker = ImagePicker();
    final video = await picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: 60),
    );
    if (video != null) {
      setState(() {
        _pickedVideo = video;
        _urlCtrl.text = video.name;
      });
      _initPreviewController(File(video.path));
    }
  }

  Future<void> _initPreviewController(File file) async {
    if (_previewController != null) {
      await _previewController!.dispose();
    }
    _previewController = VideoPlayerController.file(file);
    try {
      await _previewController!.initialize();
      _previewController!.setLooping(true);
      await _previewController!.play();
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Error initializing video preview: $e');
    }
  }

  Future<void> _publish() async {
    if (!_formKey.currentState!.validate()) return;
    if (_pickedVideo == null && _urlCtrl.text.trim().isEmpty) {
      _showSnack('اختر فيديو أو الصق رابطاً', isError: true);
      return;
    }

    setState(() => _publishing = true);
    try {
      String videoUrl;
      if (_pickedVideo != null) {
        videoUrl = await UploadApi.uploadVideo(
          File(_pickedVideo!.path),
          purpose: UploadPurpose.reelVideo,
        );
      } else {
        videoUrl = _urlCtrl.text.trim();
      }

      await ReelApi.createReel(
        title: _titleCtrl.text.trim(),
        videoUrl: videoUrl,
        subtitle: _subtitleCtrl.text.trim().isEmpty
            ? null
            : _subtitleCtrl.text.trim(),
      );

      if (!mounted) return;
      setState(() => _publishing = false);
      HapticFeedback.heavyImpact();
      await _showSuccessDialog();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _publishing = false);
      _showSnack('حدث خطأ: $e', isError: true);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    PremiumSnackBar.show(
      context,
      message: msg,
      type: isError ? SnackBarType.error : SnackBarType.success,
    );
  }

  Future<void> _showSuccessDialog() async {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'إغلاق',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (dialogContext, anim, _) {
        final nav = Navigator.of(dialogContext);
        Future.delayed(const Duration(milliseconds: 1200), () {
          if (nav.mounted && nav.canPop()) nav.pop();
        });
        return FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
          child: ScaleTransition(
            scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
            child: Center(
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.all(28),
                  margin: const EdgeInsets.symmetric(horizontal: 40),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 70, height: 70,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [AppColors.purple, Color(0xFF6E3FBF)],
                          ),
                        ),
                        child: const Icon(Icons.play_arrow_rounded,
                            color: Colors.white, size: 38),
                      ),
                      const SizedBox(height: 18),
                      const Text('نُشر بنجاح!',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          )),
                      const SizedBox(height: 6),
                      const Text(
                        'الريل بات متاحاً لمتابعيك',
                        style: TextStyle(
                            fontSize: 14, color: AppColors.greyText),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    await Future<void>.delayed(const Duration(milliseconds: 1300));
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final w = MediaQuery.sizeOf(context).width;

    return Directionality(
      textDirection: AppLocalizations.of(context).isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F8FA),
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          foregroundColor: AppColors.navy,
          title: const Text(
            'إنشاء ريل جديد',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 17,
              color: AppColors.navy,
            ),
          ),
          shape: Border(
            bottom: BorderSide(color: AppColors.navy.withValues(alpha: 0.06)),
          ),
        ),
        body: FadeTransition(
          opacity: _fadeAnim,
          child: Form(
            key: _formKey,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                w * 0.05, h * 0.02, w * 0.05, h * 0.18,
              ),
              children: [
                _buildVideoPicker(h, w),
                SizedBox(height: h * 0.025),

                _SectionCard(
                  title: 'تفاصيل الريل',
                  icon: Icons.movie_creation_outlined,
                  accentColor: AppColors.purple,
                  children: [
                    _field(
                      label: 'العنوان',
                      controller: _titleCtrl,
                      icon: Icons.title_rounded,
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                    ),
                    SizedBox(height: h * 0.014),
                    _field(
                      label: 'وصف قصير (اختياري)',
                      controller: _subtitleCtrl,
                      icon: Icons.short_text_rounded,
                      maxLines: 2,
                    ),
                  ],
                ),

                SizedBox(height: h * 0.018),

                _SectionCard(
                  title: 'مصدر الفيديو',
                  icon: Icons.link_rounded,
                  accentColor: AppColors.purple,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.purple.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.purple.withValues(alpha: 0.15),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline_rounded,
                              color: AppColors.purple, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _pickedVideo != null
                                  ? 'تم اختيار: ${_pickedVideo!.name}'
                                  : 'الصق رابطاً مباشراً، أو ارفع فيديو من معرضك بالأعلى.',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.navy,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: h * 0.014),
                    _field(
                      label: 'رابط الفيديو',
                      controller: _urlCtrl,
                      icon: Icons.link_rounded,
                      validator: (v) {
                        if (_pickedVideo != null) return null;
                        if (v == null || v.trim().isEmpty) return 'مطلوب';
                        return null;
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            padding: EdgeInsets.fromLTRB(
              w * 0.05, h * 0.014, w * 0.05, h * 0.014,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: AppColors.navy.withValues(alpha: 0.06)),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: SizedBox(
              height: h * 0.062,
              width: double.infinity,
              child: FilledButton(
                onPressed: _publishing ? null : _publish,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.purple,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: _publishing
                    ? const SizedBox(
                        width: 22, height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4, color: Colors.white,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.publish_rounded,
                              color: Colors.white, size: 20),
                          SizedBox(width: w * 0.025),
                          const Text(
                            'انشر الريل',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVideoPicker(double h, double w) {
    final hasVideo = _pickedVideo != null;
    final isInitialized = _previewController != null && _previewController!.value.isInitialized;

    return GestureDetector(
      onTap: _pickVideo,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        height: h * 0.35,
        decoration: BoxDecoration(
          gradient: hasVideo
              ? null
              : const LinearGradient(
                  colors: [Color(0xFF8C3FAF), Color(0xFF4A148C)],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
          color: hasVideo ? Colors.black : null,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: hasVideo
                ? AppColors.purple.withValues(alpha: 0.5)
                : Colors.transparent,
            width: hasVideo ? 2 : 0,
          ),
        ),
        child: hasVideo
            ? Stack(
                fit: StackFit.expand,
                children: [
                  if (isInitialized)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: _previewController!.value.aspectRatio,
                          child: VideoPlayer(_previewController!),
                        ),
                      ),
                    )
                  else
                    const Center(child: CircularProgressIndicator(color: Colors.white)),
                  // Controls Overlay Gradient
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.25),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.65),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Play/Pause Action Button
                  if (isInitialized)
                    Center(
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          setState(() {
                            if (_previewController!.value.isPlaying) {
                              _previewController!.pause();
                            } else {
                              _previewController!.play();
                            }
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            _previewController!.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 32,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    bottom: 12, right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.swap_horiz_rounded,
                              color: Colors.white, size: 14),
                          SizedBox(width: 6),
                          Text('تغيير الفيديو',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              )),
                        ],
                      ),
                    ),
                  ),
                ],
              )
            : Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 64, height: 64,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.videocam_rounded,
                        color: Colors.white,
                        size: 32,
                      ),
                    ),
                    SizedBox(height: h * 0.014),
                    const Text(
                      'ارفع فيديو الريل',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'حتى 60 ثانية · MP4',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    int maxLines = 1,
    TextInputType keyboard = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboard,
      validator: validator,
      style: const TextStyle(fontSize: 14.5, color: AppColors.navy),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: AppColors.navy.withValues(alpha: 0.6),
          fontSize: 13,
        ),
        prefixIcon: Icon(icon, color: AppColors.navy.withValues(alpha: 0.5), size: 20),
        filled: true,
        fillColor: const Color(0xFFF7F8FA),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.navy.withValues(alpha: 0.08)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.purple, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.red.shade400),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.red.shade400, width: 1.5),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accentColor;
  final List<Widget> children;
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.navy.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 16, color: accentColor),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

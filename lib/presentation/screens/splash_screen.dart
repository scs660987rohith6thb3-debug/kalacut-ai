import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../state/editor_providers.dart';
import 'home_screen.dart';
import 'onboarding_screen.dart';

/// Branded startup splash screen for Steeve Flashedits.
/// Initializes offline assets, performs crash recovery on interrupted exports,
/// cleans stale temporary caches, and routes to Onboarding or Home.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key, this.skipBootDelay = false});

  final bool skipBootDelay;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  String _status = 'Preparing offline AI workspace…';

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final repo = ref.read(projectRepositoryProvider);
      final recovered = await repo.recoverInterruptedExports();
      if (recovered > 0 && mounted) {
        setState(() => _status = 'Recovered $recovered interrupted export job(s)…');
      }

      // Extract bundled Silero VAD, Noto Sans Telugu font, and 3D LUTs offline.
      if (mounted) {
        setState(() => _status = 'Checking bundled offline AI assets…');
      }
      await ref.read(bundledAssetsProvider.future);

      // Reclaim stale temporary WAV/frame caches in background.
      ref.read(ffmpegServiceProvider).cleanupTempCache().ignore();

      final onboarded = (await repo.getSetting('onboarding_done')) == 'true';
      if (!widget.skipBootDelay) {
        await Future<void>.delayed(const Duration(milliseconds: 650));
      }
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => onboarded ? const HomeScreen() : const OnboardingScreen(),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(),
                Container(
                  width: 82,
                  height: 82,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.amber, Color(0xFFFF6B00)],
                    ),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.amber.withValues(alpha: 0.28),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.flash_on_rounded,
                    size: 46,
                    color: Colors.black,
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  AppConstants.appName,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  AppConstants.appTagline,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 28),
                const SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AppColors.amber,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _status,
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                ),
                const Spacer(),
                const Text(
                  AppConstants.developerAttribution,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.amber,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'v${AppConstants.appVersion} • Offline-First • 100% Free',
                  style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'project_hub_screen.dart';

/// Compatibility wrapper forwarding to the Phase 2 [ProjectHubScreen].
/// Preserved so any deep imports of `home_screen.dart` continue working seamlessly.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) => const ProjectHubScreen();
}

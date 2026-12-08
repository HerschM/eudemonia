import 'package:flutter/material.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'screens/action_screen_preview.dart';
import 'screens/insights_screen_preview.dart';

/// Screens of later stages that are not built in the app: Insights and Action. They are design
/// mocks drawn with mock data and live here, apart from the screens that exist in `lib/`, which
/// the preview shows as the app itself.
class DesignMocksPage extends StatelessWidget {
  const DesignMocksPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text(
            'Design mocks (not built)',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
          bottom: const TabBar(
            indicatorColor: AppColors.accentAction,
            labelColor: AppColors.textPrimary,
            unselectedLabelColor: AppColors.textSecondary,
            tabs: [Tab(text: 'Insights'), Tab(text: 'Action')],
          ),
        ),
        body: Column(
          children: [
            Container(
              key: const Key('design_mocks_notice'),
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: AppColors.cardDecoration(),
              child: const Text(
                'These screens are not in the app yet. They are design mocks of later stages, drawn with mock data.',
                style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.textSecondary),
              ),
            ),
            const Expanded(
              child: TabBarView(
                children: [InsightsScreenPreview(), ActionScreenPreview()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

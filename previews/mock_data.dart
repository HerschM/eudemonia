// Typed mock data of the design mocks (Insights and Action, `design_mocks_page.dart`): screens of
// later stages that are not built in the app. Nothing here is shown by a screen that exists in
// `lib/`; those run on the production models (see `synthesis_preview_data.dart`).

/// Action item commitment
class MockActionItem {
  final String id;
  final String description;
  final String temporalAnchor; // "05/11  02:00 PM"
  final String urgency; // "High", "Normal", "Low"
  final String originSessionId;
  final String originSessionTitle;
  final bool isCompleted;

  const MockActionItem({
    required this.id,
    required this.description,
    required this.temporalAnchor,
    required this.urgency,
    required this.originSessionId,
    required this.originSessionTitle,
    this.isCompleted = false,
  });

  MockActionItem copyWith({bool? isCompleted}) {
    return MockActionItem(
      id: id,
      description: description,
      temporalAnchor: temporalAnchor,
      urgency: urgency,
      originSessionId: originSessionId,
      originSessionTitle: originSessionTitle,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }
}

/// Calendar time block item
class MockCalendarTimeBlock {
  final String id;
  final String title;
  final String timeRange; // "14:00 - 15:00"
  final String date;

  const MockCalendarTimeBlock({
    required this.id,
    required this.title,
    required this.timeRange,
    required this.date,
  });
}

/// Insights day valence item
class MockDayValence {
  final String dayLabel; // "Mon", "Tue"
  final double valence; // -1.0 to +1.0
  final String moodSummary;

  const MockDayValence({
    required this.dayLabel,
    required this.valence,
    required this.moodSummary,
  });
}

/// Recurrent thought pattern item
class MockRecurrentPattern {
  final String id;
  final String phrase;
  final int frequencyCount;
  final int sessionCount;

  const MockRecurrentPattern({
    required this.id,
    required this.phrase,
    required this.frequencyCount,
    required this.sessionCount,
  });
}

/// Insights combined data package
class MockInsightsData {
  final List<MockDayValence> weeklyValence;
  final String dominantState;
  final Map<String, double> topicDensity;
  final List<MockRecurrentPattern> recurrentPatterns;

  const MockInsightsData({
    required this.weeklyValence,
    required this.dominantState,
    required this.topicDensity,
    required this.recurrentPatterns,
  });
}

class MockData {
  static List<MockActionItem> get actionItems => [
        const MockActionItem(
          id: 'act_1',
          description: 'Verify capture widget on locked phone',
          temporalAnchor: '05/11  02:00 PM',
          urgency: 'High',
          originSessionId: 'cluster_2',
          originSessionTitle: 'Synthesis [#S-02] Ideas',
          isCompleted: false,
        ),
        const MockActionItem(
          id: 'act_2',
          description: 'Buy replacement guitar strings (.010 gauge)',
          temporalAnchor: '06/11  10:00 AM',
          urgency: 'Normal',
          originSessionId: 'cluster_3',
          originSessionTitle: 'Synthesis [#S-03] Music Session',
          isCompleted: false,
        ),
        const MockActionItem(
          id: 'act_3',
          description: 'Review PR for background keep-alive service',
          temporalAnchor: '05/11  08:30 AM',
          urgency: 'Normal',
          originSessionId: 'cluster_1',
          originSessionTitle: 'Synthesis [#S-01] Work',
          isCompleted: true,
        ),
      ];

  static List<MockCalendarTimeBlock> get calendarTimeBlocks => const [
        MockCalendarTimeBlock(
          id: 'block_1',
          title: 'App Ideas: Lock Screen Test',
          timeRange: '14:00 - 15:00',
          date: '05/11',
        ),
      ];

  static MockInsightsData get insightsData => MockInsightsData(
        weeklyValence: const [
          MockDayValence(dayLabel: 'Mon', valence: 0.7, moodSummary: 'Constructive'),
          MockDayValence(dayLabel: 'Tue', valence: 0.5, moodSummary: 'Steady'),
          MockDayValence(dayLabel: 'Wed', valence: 0.0, moodSummary: 'Neutral'),
          MockDayValence(dayLabel: 'Thu', valence: 0.8, moodSummary: 'Flow State'),
          MockDayValence(dayLabel: 'Fri', valence: -0.4, moodSummary: 'Depleted'),
          MockDayValence(dayLabel: 'Sat', valence: 0.6, moodSummary: 'Inspired'),
          MockDayValence(dayLabel: 'Sun', valence: 0.9, moodSummary: 'Peaceful'),
        ],
        dominantState: 'Focused & Constructive (+0.6 Valence)',
        topicDensity: const {
          'Ideas': 0.58,
          'Work': 0.28,
          'Journal': 0.14,
        },
        recurrentPatterns: const [
          MockRecurrentPattern(
            id: 'pattern_1',
            phrase: 'Memory optimization on low-end Android',
            frequencyCount: 4,
            sessionCount: 3,
          ),
          MockRecurrentPattern(
            id: 'pattern_2',
            phrase: 'Morning walk capture routine',
            frequencyCount: 3,
            sessionCount: 2,
          ),
        ],
      );
}

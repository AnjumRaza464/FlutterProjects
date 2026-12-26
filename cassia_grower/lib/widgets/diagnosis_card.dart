import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/crop_diagnosis.dart';
import '../theme/app_palette.dart';

/// One card of a diagnosis: its emoji, title and text, and — on the "most
/// likely problem" card — how sure the diagnosis is, drawn as a bar.
typedef Finding = ({String emoji, String title, String body, int? percent});

/// The diagnosis as cards, in the design's order. A part the diagnosis left
/// empty gets no card.
List<Finding> findingsOf(CropDiagnosis d, AppStrings s) {
  String bullets(List<String> items) => items.length == 1
      ? items.first
      : [for (final item in items) '• $item'].join('\n');
  String steps(List<String> items) => items.length == 1
      ? items.first
      : [
          for (final (i, item) in items.indexed) '${i + 1}. $item',
        ].join('\n');

  final sure = d.confidencePercent > 0 ? d.confidencePercent : null;
  final problem = [
    if (d.problem.isNotEmpty)
      d.problem
    else if (d.healthy)
      s.looksHealthy
    else
      s.notSure,
    if (sure != null) s.confidencePercent(sure),
    if (d.reason.isNotEmpty) d.reason,
  ].join('\n');

  return [
    if (d.observed.isNotEmpty)
      (emoji: '👁️', title: s.whatISee, body: d.observed, percent: null),
    (emoji: '🎯', title: s.mostLikelyProblem, body: problem, percent: sure),
    if (d.alternatives.isNotEmpty)
      (
        emoji: '🔀',
        title: s.otherPossibilities,
        body: bullets(d.alternatives),
        percent: null,
      ),
    if (d.cause.isNotEmpty)
      (emoji: '🧪', title: s.whatIsLacking, body: d.cause, percent: null),
    if (d.treatment.isNotEmpty)
      (
        emoji: '💊',
        title: s.treatmentSteps,
        body: steps(d.treatment),
        percent: null,
      ),
    if (d.prevention.isNotEmpty)
      (
        emoji: '🛡️',
        title: s.preventionNextTime,
        body: bullets(d.prevention),
        percent: null,
      ),
    if (d.needMore.isNotEmpty)
      (emoji: '📸', title: s.forSurerDiagnosis, body: d.needMore, percent: null),
  ];
}

/// The diagnosis as plain text — what the AI Assistant keeps as chat history
/// (so a follow-up question has the diagnosis for context) and what "Copy"
/// copies.
String diagnosisPlainText(CropDiagnosis d, AppStrings s) {
  return [
    for (final (i, f) in findingsOf(d, s).indexed)
      '${i + 1}) ${f.title}:\n${f.body}',
  ].join('\n\n');
}

/// The stack of diagnosis cards, shown inline wherever a diagnosis result
/// needs to appear (the AI Assistant chat thread).
class DiagnosisCards extends StatelessWidget {
  const DiagnosisCards({super.key, required this.diagnosis, required this.strings});

  final CropDiagnosis diagnosis;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    if (!diagnosis.isPlant) {
      return FindingCard(
        finding: (
          emoji: '🚫',
          title: s.notACropTitle,
          body: diagnosis.summary.isNotEmpty ? diagnosis.summary : s.notACropBody,
          percent: null,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final finding in findingsOf(diagnosis, s)) FindingCard(finding: finding),
      ],
    );
  }
}

/// One card of the diagnosis: white, with the design's gold edge on the side
/// the text starts from. It rises into place as it appears.
class FindingCard extends StatelessWidget {
  const FindingCard({super.key, required this.finding});

  final Finding finding;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final percent = finding.percent;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOut,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 14 * (1 - t)), child: child),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        // The gold shows only as a strip, beside the white box laid over it.
        decoration: BoxDecoration(
          color: c.gold,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
                color: Color(0x144A2F1B), blurRadius: 20, offset: Offset(0, 6)),
          ],
        ),
        child: Container(
          margin: const EdgeInsetsDirectional.only(start: 4),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.card,
            border: Border.all(color: c.line),
            borderRadius: const BorderRadiusDirectional.horizontal(
              start: Radius.circular(12),
              end: Radius.circular(16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${finding.emoji} ${finding.title}',
                style: TextStyle(
                    color: c.green, fontWeight: FontWeight.w700, fontSize: 16),
              ),
              const SizedBox(height: 6),
              Text(
                finding.body,
                style: TextStyle(color: c.ink, fontSize: 15, height: 1.7),
              ),
              if (percent != null) ConfidenceBar(percent: percent),
            ],
          ),
        ),
      ),
    );
  }
}

/// How sure a diagnosis is, as a bar that fills from amber to green.
class ConfidenceBar extends StatelessWidget {
  const ConfidenceBar({super.key, required this.percent});

  final int percent;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      height: 9,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.line,
        borderRadius: BorderRadius.circular(9),
      ),
      child: FractionallySizedBox(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: percent.clamp(0, 100) / 100,
        child: const DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.all(Radius.circular(9)),
            gradient: LinearGradient(
              begin: AlignmentDirectional.centerStart,
              end: AlignmentDirectional.centerEnd,
              colors: [Color(0xFFE0A21B), Color(0xFF2F7A3F)],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:fluent_ui/fluent_ui.dart';

class TextbookHomeScreen extends StatelessWidget {
  const TextbookHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ScaffoldPage.scrollable(
      header: const PageHeader(
        title: Text('Textbook Database'),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Textbook Database',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF1f2937)),
              ),
              const SizedBox(height: 4),
              const Text(
                'Select a syllabus database to manage book master logs, record distributions, or view zonal reports.',
                style: TextStyle(fontSize: 14, color: Color(0xFF6b7280)),
              ),
              const SizedBox(height: 32),

              Row(
                children: [
                  _SyllabusCard(
                    title: 'NCERT Syllabus',
                    description: 'National Council of Educational Research and Training textbooks catalog, school distribution ledgers, and distribution analytics reports.',
                    icon: FluentIcons.book_answers,
                    color: const Color(0xFF6366f1),
                    onTap: () {
                      // Mock navigation or filter setting
                    },
                  ),
                  const SizedBox(width: 24),
                  _SyllabusCard(
                    title: 'Samacheer Kalvi',
                    description: 'Tamil Nadu State Board Samacheer Kalvi textbooks catalog, school distribution ledgers, and distribution analytics reports.',
                    icon: FluentIcons.stack,
                    color: const Color(0xFF10b981),
                    onTap: () {
                      // Mock navigation or filter setting
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SyllabusCard extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _SyllabusCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey[200]!),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 16,
                offset: const Offset(0, 8),
              )
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 16),
                  Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1f2937))),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                description,
                style: const TextStyle(fontSize: 13, color: Color(0xFF6b7280), height: 1.5),
              ),
              const SizedBox(height: 32),
              Container(
                width: double.infinity,
                height: 44,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('Explore \$title', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    const SizedBox(width: 8),
                    const Icon(FluentIcons.chevron_right, color: Colors.white, size: 14),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

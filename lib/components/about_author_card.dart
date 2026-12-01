import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../constants.dart';
import '../theme/app_theme.dart';

/// Card describing Payamzone Messenger and its core capabilities.
class AboutPayamzoneCard extends StatelessWidget {
  final AppPalette palette;

  const AboutPayamzoneCard({super.key, required this.palette});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.surfaceCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [palette.sentBubbleStart, palette.sentBubbleEnd],
                  ),
                ),
                child: ClipOval(
                  child: Image.asset('images/logo-lg.jpeg', fit: BoxFit.cover),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$kAppName Messenger',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Version 1.0.0 · Private & offline-ready',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Payamzone is a modern real-time messaging app built with Flutter and Socket.IO. '
            'It combines instant WebSocket delivery, an offline-first SQLite message queue, '
            'automatic room synchronization, encrypted JWT session storage, and customizable '
            'light, dark, and color themes.',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 13.5,
              height: 1.48,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _InfoChip(
                icon: FontAwesomeIcons.bolt,
                label: 'Real-Time Socket.IO',
                palette: palette,
              ),
              _InfoChip(
                icon: FontAwesomeIcons.database,
                label: 'Offline SQLite Queue',
                palette: palette,
              ),
              _InfoChip(
                icon: FontAwesomeIcons.arrowsRotate,
                label: 'Auto Room Sync',
                palette: palette,
              ),
              _InfoChip(
                icon: FontAwesomeIcons.shieldHalved,
                label: 'JWT Auth & Refresh',
                palette: palette,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Animated card highlighting the author and opening his full profile sheet.
class AboutAuthorCard extends StatefulWidget {
  final AppPalette palette;

  const AboutAuthorCard({super.key, required this.palette});

  @override
  State<AboutAuthorCard> createState() => _AboutAuthorCardState();
}

class _AboutAuthorCardState extends State<AboutAuthorCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _openFullProfile() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _AuthorFullProfileSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.surfaceCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AnimatedBuilder(
                animation: _pulseController,
                builder: (context, child) {
                  final scale = 1.0 + (_pulseController.value * 0.05);
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      width: 66,
                      height: 66,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            palette.sentBubbleStart,
                            palette.sentBubbleEnd,
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: palette.accent.withValues(
                              alpha: 0.22 + (_pulseController.value * 0.16),
                            ),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: child,
                    ),
                  );
                },
                child: ClipOval(
                  child: Image.asset(
                    'images/author-avatar.png',
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sayed Mohammad Hashimi',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Engineer Hashimi · Afghanistan',
                      style: TextStyle(
                        color: palette.accentStrong,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: palette.accentSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'developed by hashimi',
                        style: TextStyle(
                          color: palette.accentStrong,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Third-semester Computer Science (Software Engineering) student at Kabul University '
            'and Mahmood Tarzi High School graduate (2024, Kankoor 340/360). '
            'Passionate about Python, Flutter, backend engineering, and AI/Machine Learning.',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 13.5,
              height: 1.48,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final skill in const [
                'Python',
                'Flutter & Dart',
                'Django & DRF',
                'Flask',
                'WebSockets',
                'PostgreSQL',
                'TensorFlow',
                'OpenCV & MediaPipe',
              ])
                _SkillTag(label: skill, palette: palette),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.canvas,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FaIcon(
                  FontAwesomeIcons.quoteLeft,
                  size: 13,
                  color: palette.accentStrong,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Technology should not only drive innovation, but also improve people\'s lives, '
                    'empower communities, and build a better future.',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 12.5,
                      fontStyle: FontStyle.italic,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _openFullProfile,
              icon: const FaIcon(FontAwesomeIcons.idBadge, size: 15),
              label: const Text('View Full Developer Profile'),
              style: OutlinedButton.styleFrom(
                foregroundColor: palette.accentStrong,
                side: BorderSide(color: palette.accent.withValues(alpha: 0.5)),
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthorFullProfileSheet extends StatelessWidget {
  const _AuthorFullProfileSheet();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: palette.surfaceCard,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(top: BorderSide(color: palette.border)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 68,
                          height: 68,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [
                                palette.sentBubbleStart,
                                palette.sentBubbleEnd,
                              ],
                            ),
                          ),
                          child: ClipOval(
                            child: Image.asset(
                              'images/author-avatar.png',
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Sayed Mohammad Hashimi',
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Engineer Hashimi · Born June 15, 2008 · Afghanistan',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _ProfileDetailBlock(
                      title: 'Education',
                      palette: palette,
                      items: const [
                        '3rd-semester Computer Science student at Kabul University (Faculty of Computer Science, Software Engineering Department).',
                        'Graduated from Mahmood Tarzi High School in 2024.',
                        'Kankoor Examination Score: 340 / 360.',
                      ],
                    ),
                    _ProfileDetailBlock(
                      title: 'Technical Skills',
                      palette: palette,
                      items: const [
                        'Languages: Python (~2 years, strongest), Java, Dart, HTML & CSS.',
                        'Backend: Django, Django REST Framework, Flask, REST APIs, JWT Auth, WebSockets, Django Channels.',
                        'Mobile & DB: Flutter, SQL, MySQL, PostgreSQL, Git & GitHub.',
                        'AI & ML: Supervised ML, KNN, Neural Networks, TensorFlow, XGBoost, NumPy, Pandas, Matplotlib, SciPy, Numba, OpenCV & MediaPipe.',
                        'CS & Math: Data Structures & Algorithms, Genetic Algorithms, A* Search, Backtracking, Greedy & Graph Algorithms, Linear Algebra, Probability, Calculus.',
                      ],
                    ),
                    _ProfileDetailBlock(
                      title: 'Courses & Certifications',
                      palette: palette,
                      items: const [
                        'Supervised Machine Learning: Regression and Classification – Coursera.',
                        'Advanced Learning Algorithms – Coursera.',
                        'Python programming challenge initiative & related Stanford course.',
                      ],
                    ),
                    _ProfileDetailBlock(
                      title: 'Projects & Experience',
                      palette: palette,
                      items: const [
                        'Payamzone & Veylo – Real-time Flutter mobile chat applications.',
                        'Chat Application Backend – Django, DRF, Django Channels & WebSockets.',
                        'Portfolio Blog – Flask, PostgreSQL, HTML, CSS & Bootstrap.',
                        'Computer Vision Project – Face & hand tracking with Python, OpenCV & MediaPipe.',
                        'Electronic library platform & database-driven Django REST systems.',
                      ],
                    ),
                    _ProfileDetailBlock(
                      title: 'Interests & Goals',
                      palette: palette,
                      items: const [
                        'Interests: AI, ML, NLP, Deep Learning, Computer Vision, Chess, Anime, and scientific innovation.',
                        'Learning Focus: Data Engineering, MLOps, LLMs, RAG, AI Agents, and scalable software architecture.',
                        'Career Vision: Become a Software & AI Engineer, contribute globally via remote engineering, pursue postgraduate study in the US or Japan, and build technology that empowers communities.',
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ProfileDetailBlock extends StatelessWidget {
  final String title;
  final List<String> items;
  final AppPalette palette;

  const _ProfileDetailBlock({
    required this.title,
    required this.items,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: palette.canvas,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                color: palette.accentStrong,
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '•  ',
                      style: TextStyle(
                        color: palette.accentStrong,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        item,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13,
                          height: 1.42,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final FaIconData icon;
  final String label;
  final AppPalette palette;

  const _InfoChip({
    required this.icon,
    required this.label,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.accentSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FaIcon(icon, size: 11, color: palette.accentStrong),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: palette.accentStrong,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SkillTag extends StatelessWidget {
  final String label;
  final AppPalette palette;

  const _SkillTag({required this.label, required this.palette});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: palette.canvas,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: palette.textPrimary,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

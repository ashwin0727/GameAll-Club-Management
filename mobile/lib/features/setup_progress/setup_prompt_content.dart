import 'package:flutter/material.dart';

import '../../core/routing/app_routes.dart';
import 'setup_progress.dart';

class PromptCta {
  const PromptCta(this.label, this.route);
  final String label;
  final String route;
}

class PromptContent {
  const PromptContent({required this.art, required this.title, required this.body, required this.perks, required this.cta});

  /// 'membership', 'coaching', 'member-card', 'coach' or 'students': which picture is drawn.
  final String art;
  final String title;
  final String body;
  final List<(IconData, String)> perks;
  final PromptCta cta;
}

PromptContent promptContent(SetupPrompt p) => switch (p) {
      SetupPrompt.noPlan => const PromptContent(
          art: 'membership',
          title: 'Create a Plan for Memberships & Track Your Members Easily',
          body: 'Set up membership plans, enroll players, manage validity and keep your club running on auto-pilot.',
          perks: [(Icons.layers_outlined, 'Create Plans'), (Icons.person_add_alt_1_outlined, 'Add Members'), (Icons.autorenew, 'Track & Renew')],
          cta: PromptCta('Create Membership Plan', AppRoutes.membershipPlanNew),
        ),
      SetupPrompt.noProgram => const PromptContent(
          art: 'coaching',
          title: 'Start a Coaching Program & Grow Your Academy',
          body: 'Create coaching programs, add coaches, schedule batches and bring more players to your venue.',
          perks: [(Icons.school_outlined, 'Create Program'), (Icons.groups_outlined, 'Add Coaches'), (Icons.calendar_month_outlined, 'Schedule Batches')],
          cta: PromptCta('Create Coaching Program', AppRoutes.coachingProgramNew),
        ),
      SetupPrompt.noMembers => const PromptContent(
          art: 'member-card',
          title: 'Your Membership Plan is Ready! Now Add Members',
          body: 'Start enrolling members, track their activity, and manage renewals effortlessly.',
          perks: [(Icons.groups_outlined, 'Add Members'), (Icons.bar_chart_rounded, 'Track Usage'), (Icons.notifications_none_rounded, 'Get Renewal Alerts')],
          cta: PromptCta('Add Member', AppRoutes.membershipsNew),
        ),
      SetupPrompt.noCoach => const PromptContent(
          art: 'coach',
          title: 'Your Coaching Program is Ready! Add a Coach to Get Started',
          body: 'Assign a coach to your program, set schedules and start taking student enrollments.',
          perks: [(Icons.person_add_alt_1_outlined, 'Add Coach'), (Icons.calendar_month_outlined, 'Set Schedule'), (Icons.groups_outlined, 'Invite Students')],
          cta: PromptCta('Add Coach', AppRoutes.coachingCoachAdd),
        ),
      SetupPrompt.noStudents => const PromptContent(
          art: 'students',
          title: 'Your Coaching is All Set! Now Add Students',
          body: 'Enroll students to your coaching program and start your training sessions.',
          perks: [(Icons.person_add_alt_1_outlined, 'Add Students'), (Icons.calendar_month_outlined, 'Manage Batches'), (Icons.bar_chart_rounded, 'Track Progress')],
          cta: PromptCta('Add Students', AppRoutes.coachingStudentNew),
        ),
    };

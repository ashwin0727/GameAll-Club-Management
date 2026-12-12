/// How far a club has got with Memberships and Coaching. A count is null when the person may not see that module.
class SetupProgress {
  const SetupProgress({this.plans, this.members, this.programs, this.coaches, this.students});
  final int? plans;
  final int? members;
  final int? programs;
  final int? coaches;
  final int? students;

  /// Parses what get_setup_progress returns; anything unexpected reads as "nothing to say".
  factory SetupProgress.fromJson(dynamic data) {
    if (data is! Map) return const SetupProgress();
    int? n(Object? v) => v is num ? v.toInt() : null;
    return SetupProgress(plans: n(data['plans']), members: n(data['members']), programs: n(data['programs']), coaches: n(data['coaches']), students: n(data['students']));
  }
}

enum SetupPrompt { noPlan, noMembers, noProgram, noCoach, noStudents }

/// Every "get started" popup that applies, Memberships first. Each module is judged on its own, so a club with neither a plan nor a program
/// gets both (shown as slides). Membership: no plan, else no members. Coaching: no program, else no coach, else no students (students need a
/// coach first). A module the person cannot see (null) is never mentioned.
List<SetupPrompt> chooseSetupPrompts(SetupProgress p) {
  final out = <SetupPrompt>[];
  if (p.plans != null) {
    if (p.plans == 0) {
      out.add(SetupPrompt.noPlan);
    } else if (p.members == 0) {
      out.add(SetupPrompt.noMembers);
    }
  }
  if (p.programs != null) {
    if (p.programs == 0) {
      out.add(SetupPrompt.noProgram);
    } else if (p.coaches == 0) {
      out.add(SetupPrompt.noCoach);
    } else if (p.students == 0) {
      out.add(SetupPrompt.noStudents);
    }
  }
  return out;
}

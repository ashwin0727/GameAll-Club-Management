import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/staff.dart';
import '../../data/repositories/repository_providers.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/skeleton.dart';
import '../authentication/session_controller.dart';
import 'access_summary.dart';
import 'staff_common.dart';
import 'staff_credentials_card.dart';
import '../../shared/widgets/app_dropdown.dart';
import '../../shared/widgets/smooth_switcher.dart';

/// Users & Roles → Staff → Add — mirrors add-staff-page.tsx (3-step wizard).
class AddStaffScreen extends ConsumerStatefulWidget {
  const AddStaffScreen({super.key});

  @override
  ConsumerState<AddStaffScreen> createState() => _AddStaffScreenState();
}

class _AddStaffScreenState extends ConsumerState<AddStaffScreen> {
  int _step = 0;
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _notes = TextEditingController();
  String? _roleId;
  bool _isPrimary = true;

  List<RoleRow> _roles = const [];
  bool _busy = false;
  String? _error;
  CreateStaffResult? _result;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRoles());
  }

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _email.dispose();
    _phone.dispose();
    _notes.dispose();
    super.dispose();
  }

  String? get _facilityId => ref.read(sessionControllerProvider).facility?.id;

  Future<void> _loadRoles() async {
    final fid = _facilityId;
    if (fid == null) return;
    try {
      final roles = (await ref.read(staffRepositoryProvider).listRoles(fid))
          .where((r) => r.isActive && r.key != 'owner')
          .toList();
      if (!mounted) return;
      setState(() {
        _roles = roles;
        _roleId ??= roles
            .cast<RoleRow?>()
            .firstWhere((r) => r?.key == 'staff', orElse: () => roles.isEmpty ? null : roles.first)
            ?.id;
        _loading = false;
      });
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  String get _fullName => '${_firstName.text.trim()} ${_lastName.text.trim()}'.trim();

  bool get _emailValid => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_email.text.trim());

  void _next() {
    setState(() => _error = null);
    if (_step == 0) {
      if (_firstName.text.trim().isEmpty) return setState(() => _error = "Enter the staff member's first name.");
      if (_lastName.text.trim().isEmpty) return setState(() => _error = "Enter the staff member's last name.");
      if (!_emailValid) return setState(() => _error = 'Enter a valid email address.');
    }
    if (_step == 1 && _roleId == null) return setState(() => _error = 'Choose a role.');
    setState(() => _step = (_step + 1).clamp(0, 2));
  }

  Future<void> _submit() async {
    final fid = _facilityId;
    if (fid == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(staffRepositoryProvider).createStaff(
            facilityId: fid,
            firstName: _firstName.text.trim(),
            lastName: _lastName.text.trim(),
            email: _email.text.trim(),
            phone: _phone.text.trim(),
            roleId: _roleId!,
            isPrimary: _isPrimary,
            notes: _notes.text.trim(),
          );
      if (mounted) setState(() => _result = res);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    if (!session.can('USERS_CREATE')) {
      return const StaffPermissionDenied(message: "You don't have permission to add staff.", title: 'Add Staff');
    }

    final facilityName = session.facility?.name ?? 'this facility';
    final selectedRole = _roles.cast<RoleRow?>().firstWhere((r) => r?.id == _roleId, orElse: () => null);

    if (_result != null) return _resultView(facilityName);

    return Scaffold(
      appBar: AppBar(title: const Text('Add Staff')),
      body: SafeArea(
        child: SmoothSwitcher(child: _loading
            ? const _AddStaffSkeleton()
            : ListView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  Text('Invite a new staff member to your facility.', style: AppTypography.secondary(context)),
                  const SizedBox(height: AppSpacing.md),
                  _Stepper(step: _step),
                  const SizedBox(height: AppSpacing.lg),
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_step == 0) ...[
                          const Text('Basic Information', style: TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: AppSpacing.sm),
                          TextField(
                            controller: _firstName,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(labelText: 'First name *'),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TextField(
                            controller: _lastName,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(labelText: 'Last name *'),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TextField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Email address *',
                              helperText: 'For contact only, staff sign in with a login we generate.',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TextField(controller: _phone, decoration: const InputDecoration(labelText: 'Phone Number')),
                          const SizedBox(height: AppSpacing.sm),
                          TextField(
                            controller: _notes,
                            maxLines: 3,
                            maxLength: 500,
                            decoration: const InputDecoration(labelText: 'Notes (Optional)'),
                          ),
                        ] else if (_step == 1) ...[
                          const Text('Access & Role', style: TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: AppSpacing.sm),
                          AppDropdown<String>(
                            initialValue: _roleId,
                            decoration: const InputDecoration(labelText: 'Role *'),
                            items: _roles
                                .map((r) => DropdownMenuItem(value: r.id, child: Text(r.name)))
                                .toList(),
                            onChanged: (v) => setState(() => _roleId = v),
                          ),
                          if (selectedRole?.description != null) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Text(selectedRole!.description!, style: AppTypography.caption(context)),
                          ],
                          if (_roleId != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            _RoleAccessPreview(key: ValueKey(_roleId), roleId: _roleId!),
                          ],
                          const SizedBox(height: AppSpacing.sm),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: _isPrimary,
                            onChanged: (v) => setState(() => _isPrimary = v ?? true),
                            title: Text('Make $facilityName their primary facility'),
                          ),
                          Text(
                            'Access is scoped to $facilityName. You can grant access to other facilities from the '
                            'staff member’s details afterwards.',
                            style: AppTypography.caption(context),
                          ),
                        ] else ...[
                          const Text('Review & Invite', style: TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: AppSpacing.sm),
                          _review('Full name', _fullName),
                          _review('Contact email', _email.text),
                          _review('Phone', _phone.text.isEmpty ? '-' : _phone.text),
                          _review('Role', selectedRole?.name ?? '-'),
                          _review('Facility', facilityName),
                          _review('Primary facility', _isPrimary ? 'Yes' : 'No'),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            'A sign-in will be created for them, a @gameall.co login and a default password, shown to '
                            'you once the staff member is added. They must set their own password on first sign-in.',
                            style: AppTypography.caption(context),
                          ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Text(_error!, style: const TextStyle(color: AppColors.destructive)),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            Expanded(
                              child: SecondaryButton(
                                label: _step == 0 ? 'Cancel' : 'Back',
                                onPressed: _busy
                                    ? null
                                    : () => _step == 0 ? context.pop() : setState(() => _step--),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: _step < 2
                                  ? PrimaryButton(label: 'Next', isLoading: false, onPressed: _next)
                                  : PrimaryButton(
                                      label: 'Add Staff',
                                      loadingLabel: 'Adding…',
                                      isLoading: _busy,
                                      onPressed: _submit,
                                    ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              )),
      ),
    );
  }

  Widget _review(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(k, style: AppTypography.caption(context))),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );

  Widget _resultView(String facilityName) {
    final r = _result!;
    return Scaffold(
      appBar: AppBar(title: const Text('Add Staff')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                children: [
                  const Icon(Icons.check_circle_outline, size: 40, color: AppColors.success),
                  const SizedBox(height: AppSpacing.sm),
                  Text('$_fullName was added', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    "Share these sign-in details with them. They'll set their own password the first time they sign in.",
                    textAlign: TextAlign.center,
                    style: AppTypography.secondary(context),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  StaffCredentialsCard(loginEmail: r.loginEmail, password: r.temporaryPassword),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Lost the password? Open the staff member and choose Reset Password to generate and reveal a new '
                    'one. The old one stops working.',
                    textAlign: TextAlign.center,
                    style: AppTypography.caption(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            PrimaryButton(
              label: 'View $_fullName',
              isLoading: false,
              onPressed: () => context.pushReplacement('/users-roles/staff/${r.userId}'),
            ),
            const SizedBox(height: AppSpacing.sm),
            SecondaryButton(label: 'Back to Staff', onPressed: () => context.pop()),
          ],
        ),
      ),
    );
  }
}

/// What the chosen role lets a new staff member open, so the owner sees the result before inviting them.
class _RoleAccessPreview extends ConsumerStatefulWidget {
  const _RoleAccessPreview({super.key, required this.roleId});

  final String roleId;

  @override
  ConsumerState<_RoleAccessPreview> createState() => _RoleAccessPreviewState();
}

class _RoleAccessPreviewState extends ConsumerState<_RoleAccessPreview> {
  late final Future<RoleDetail> _role = ref.read(staffRepositoryProvider).getRole(widget.roleId);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<RoleDetail>(
      future: _role,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SkeletonCard(child: AppSkeleton(width: 160, height: 13));
        }
        if (snap.hasError || !snap.hasData) {
          return Text('Could not load what this role can open.', style: AppTypography.caption(context));
        }
        return AccessSummary(held: snap.data!.permissionKeys.toSet());
      },
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.step});
  final int step;

  @override
  Widget build(BuildContext context) {
    const labels = ['Basic Info', 'Access & Role', 'Review'];
    return Row(
      children: [
        for (var i = 0; i < 3; i++) ...[
          CircleAvatar(
            radius: 12,
            backgroundColor: i <= step ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Text('${i + 1}',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: i <= step ? Theme.of(context).colorScheme.onPrimary : null)),
          ),
          const SizedBox(width: 6),
          Text(labels[i], style: TextStyle(fontSize: 12, fontWeight: i == step ? FontWeight.w700 : FontWeight.w400)),
          if (i < 2) const Expanded(child: Divider(indent: 8, endIndent: 8)),
        ],
      ],
    );
  }
}

class _AddStaffSkeleton extends StatelessWidget {
  const _AddStaffSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: const [
        AppSkeleton(width: 220, height: 13),
        SizedBox(height: AppSpacing.md),
        _StepperSkeleton(),
        SizedBox(height: AppSpacing.lg),
        SkeletonCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSkeleton(width: 140, height: 15),
              SizedBox(height: AppSpacing.md),
              AppSkeleton(height: 44, radius: 8),
              SizedBox(height: AppSpacing.sm),
              AppSkeleton(height: 44, radius: 8),
              SizedBox(height: AppSpacing.sm),
              AppSkeleton(height: 44, radius: 8),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepperSkeleton extends StatelessWidget {
  const _StepperSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        AppSkeleton(width: 24, height: 24, radius: 12),
        SizedBox(width: 6),
        AppSkeleton(width: 60, height: 11),
        SizedBox(width: 8),
        Expanded(child: AppSkeleton(height: 1)),
        SizedBox(width: 8),
        AppSkeleton(width: 24, height: 24, radius: 12),
        SizedBox(width: 6),
        AppSkeleton(width: 70, height: 11),
        SizedBox(width: 8),
        Expanded(child: AppSkeleton(height: 1)),
        SizedBox(width: 8),
        AppSkeleton(width: 24, height: 24, radius: 12),
        SizedBox(width: 6),
        AppSkeleton(width: 50, height: 11),
      ],
    );
  }
}

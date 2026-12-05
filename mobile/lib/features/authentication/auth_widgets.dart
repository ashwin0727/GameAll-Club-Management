import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart' show AppColorTokensX;
import '../../core/theme/app_radius.dart';
import '../../shared/widgets/brand_logo.dart';
import '../../core/theme/app_spacing.dart';

/// Full-bleed dark background with the green radial glow from the auth
/// mockups — a deep navy base lit from the upper-left by GameAll Green.
class AuthGradientBackground extends StatelessWidget {
  const AuthGradientBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(color: tokens.surface0),
      child: Stack(
        children: [
          Positioned(
            top: -160,
            left: -120,
            child: _Glow(color: tokens.primary.withValues(alpha: 0.22), size: 420),
          ),
          Positioned(
            top: 40,
            right: -160,
            child: _Glow(color: tokens.primary.withValues(alpha: 0.10), size: 360),
          ),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        height: size,
        width: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

/// Auth screen body. The header + form block ([top]) is nudged down from
/// the top edge and the CTA + footer block ([bottom]) sits toward the
/// bottom, with breathing room between them — the vertical rhythm of the
/// mockups. Collapses gracefully and scrolls when the keyboard is up or
/// the form is tall.
class AuthLayout extends StatelessWidget {
  const AuthLayout({super.key, required this.top, required this.bottom});

  final List<Widget> top;
  final List<Widget> bottom;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header + form block, vertically centred in the space above the
        // pinned CTA. Scrolls when the keyboard is up or the form is tall.
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Column(
                  // Content sits low — flush above the pinned button, with
                  // the empty space kept above the header instead of below
                  // the form.
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ...top,
                    const SizedBox(height: 80),
                  ],
                ),
              ),
            ),
          ),
        ),
        ...bottom,
        const SizedBox(height: AppSpacing.lg2),
      ],
    );
  }
}

/// The input style of the redesigned auth pages: white fields with a soft lilac outline and a purple ring on focus. The app-wide
/// input fill is the lilac one, so these pages wrap their form in a [Theme] built from this.
ThemeData authFieldsTheme(BuildContext context) {
  final base = Theme.of(context);
  final outline = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: Color(0xFFE5E1EF)),
  );
  return base.copyWith(
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      filled: true,
      fillColor: Colors.white,
      border: outline,
      enabledBorder: outline,
      focusedBorder: outline.copyWith(borderSide: BorderSide(color: context.tokens.primary, width: 1.6)),
    ),
  );
}

/// The bright-green gradient pill CTA from the auth mockups, with a soft
/// green glow. Mirrors [PrimaryButton]'s loading/disabled behaviour.
class AuthGradientButton extends StatelessWidget {
  const AuthGradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.loadingLabel,
    this.radius,
    this.labelSize = 16,
    this.labelWeight = FontWeight.w500,
    this.trailing,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final String? loadingLabel;

  /// Corner radius; the full pill when null.
  final double? radius;

  /// Label size and weight. The defaults are the original look, so only screens that ask for more are affected.
  final double labelSize;
  final FontWeight labelWeight;

  /// An icon at the right end of the button (the label stays centred), e.g. an arrow.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final disabled = isLoading || onPressed == null;
    final corner = radius ?? AppRadius.sm;
    return Opacity(
      opacity: disabled ? 0.6 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(corner),
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(tokens.primary, Colors.white, 0.16)!,
              tokens.primary,
            ],
          ),
          boxShadow: disabled
              ? null
              : [
                  BoxShadow(
                    color: tokens.primary.withValues(alpha: 0.55),
                    blurRadius: 36,
                    spreadRadius: -4,
                    offset: const Offset(0, 10),
                  ),
                ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(corner),
            onTap: disabled ? null : onPressed,
            child: Container(
              height: _kAuthButtonHeight,
              width: double.infinity,
              alignment: Alignment.center,
              child: isLoading
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: tokens.onPrimary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            loadingLabel ?? label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.onPrimary,
                              fontWeight: labelWeight,
                              fontSize: labelSize,
                            ),
                          ),
                        ),
                      ],
                    )
                  : trailing == null
                      ? Text(
                          label,
                          style: TextStyle(
                            color: tokens.onPrimary,
                            fontWeight: labelWeight,
                            fontSize: labelSize,
                          ),
                        )
                      : Stack(
                          fit: StackFit.expand,
                          children: [
                            Center(
                              child: Text(
                                label,
                                style: TextStyle(
                                  color: tokens.onPrimary,
                                  fontWeight: labelWeight,
                                  fontSize: labelSize,
                                ),
                              ),
                            ),
                            Positioned(
                              right: 22,
                              top: 0,
                              bottom: 0,
                              child: Center(child: IconTheme(data: IconThemeData(color: tokens.onPrimary, size: 26), child: trailing!)),
                            ),
                          ],
                        ),
            ),
          ),
        ),
      ),
    );
  }
}

const double _kAuthButtonHeight = 56;

/// The lower-emphasis "mobile" alternative button — same tall pill as
/// [AuthGradientButton] but an outlined dark surface, per the mockups.
class AuthOutlineButton extends StatelessWidget {
  const AuthOutlineButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.surface1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10)), side: BorderSide(color: tokens.borderColor)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Container(
          height: _kAuthButtonHeight,
          width: double.infinity,
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: tokens.textPrimary),
              const SizedBox(width: AppSpacing.md),
              Text(
                label,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The "or" rule between the primary CTA and the mobile alternative.
class AuthOrDivider extends StatelessWidget {
  const AuthOrDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final line = Expanded(child: Divider(color: tokens.borderColor));
    return Row(
      children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Text('or', style: TextStyle(color: tokens.textSecondary)),
        ),
        line,
      ],
    );
  }
}

/// "Already have an account? Log in" / "New here? Create an account".
class AuthFooterPrompt extends StatelessWidget {
  const AuthFooterPrompt({
    super.key,
    required this.prompt,
    required this.action,
    required this.onTap,
    this.actionKey,
  });

  final String prompt;
  final String action;
  final VoidCallback onTap;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    // A Wrap, not a Row: at a large text size the action drops to the next line instead of overflowing.
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(prompt, style: TextStyle(fontSize: 17, color: tokens.textSecondary)),
        // A real button with a 48 px tap area (the old bare text was only as big as its letters and often missed).
        TextButton(
          key: actionKey,
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: tokens.primary,
            minimumSize: const Size(64, 52),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          child: Text(action, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

/// Segmented password-strength indicator. Purely visual feedback — the
/// actual acceptance rule stays with [Validators.password].
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({super.key, required this.password});

  final String password;

  static const _labels = ['', 'Weak', 'Fair', 'Strong', 'Very strong'];

  /// 0 empty · 1 weak · 2 fair · 3 strong · 4 very strong.
  int get _score {
    if (password.isEmpty) return 0;
    if (password.length < 8) return 1;
    final hasUpper = password.contains(RegExp(r'[A-Z]'));
    final hasLower = password.contains(RegExp(r'[a-z]'));
    final hasDigit = password.contains(RegExp(r'[0-9]'));
    final hasSpecial = password.contains(RegExp(r'[^A-Za-z0-9]'));
    final classes =
        [hasUpper, hasLower, hasDigit, hasSpecial].where((x) => x).length;
    // Every class + a long password = the top rating.
    if (classes == 4 && password.length >= 12) return 4;
    if (classes >= 3 && password.length >= 10) return 3;
    if (classes >= 2) return 2;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final score = _score;
    final active = score; // one filled segment per point (0..4)
    final color = switch (score) {
      0 || 1 => tokens.destructive,
      2 => tokens.warning,
      3 => tokens.info,
      _ => tokens.primary,
    };
    return Row(
      children: [
        for (var i = 0; i < 4; i++) ...[
          Expanded(
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                color: i < active ? color : tokens.surface2,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          if (i < 3) const SizedBox(width: AppSpacing.sm),
        ],
        const SizedBox(width: AppSpacing.md),
        Text(
          password.isEmpty ? '' : _labels[score],
          style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

/// The GameAll wordmark, shown at the top of the Log in screen.
class AuthBrandMark extends StatelessWidget {
  const AuthBrandMark({super.key});

  @override
  Widget build(BuildContext context) {
    return BrandLogo(height: 36, alignment: Alignment.centerLeft);
  }
}

void showComingSoon(BuildContext context, String feature) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$feature is coming soon.')));
}

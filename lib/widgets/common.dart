import 'package:flutter/material.dart';

import '../core/app_icons.dart';
import '../core/context_ext.dart';
import '../core/format.dart';
import '../data/database/app_database.dart';

/// Rounded surface used for all cards.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.onLongPress,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Material(
      color: color ?? cs.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// A money amount. Always laid out left-to-right so signs and digits never
/// get reordered inside right-to-left (Arabic) screens.
class AmountText extends StatelessWidget {
  const AmountText(
    this.value, {
    super.key,
    this.style,
    this.signed = false,
    this.color,
    this.colorBySign = true,
    this.textAlign,
  });

  final int value;
  final TextStyle? style;
  final bool signed;
  final Color? color;
  final bool colorBySign;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final fin = context.fin;
    Color? c = color;
    if (c == null && colorBySign) {
      c = value > 0 ? fin.income : (value < 0 ? fin.expense : null);
    }
    final base = style ?? context.tt.bodyLarge!;
    return Text(
      signed ? f.signed(value) : f.money(value),
      textDirection: TextDirection.ltr,
      textAlign: textAlign,
      style: base.copyWith(color: c),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: context.tt.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.message, this.action});

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: context.cs.outline),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.tt.bodyLarge?.copyWith(color: context.cs.onSurfaceVariant),
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({super.key, required this.category, this.size = 44});

  final CategoryRow category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.color);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        shape: BoxShape.circle,
      ),
      child: Icon(iconFor(category.icon), color: color, size: size * 0.52),
    );
  }
}

/// Asks the user to confirm an action. Returns true only when confirmed.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final l = context.l;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.cancel)),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: ctx.fin.expenseStrong,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(64, 44),
                )
              : FilledButton.styleFrom(minimumSize: const Size(64, 44)),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

void showSnack(BuildContext context, String message, {SnackBarAction? action}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(content: Text(message), action: action));
}

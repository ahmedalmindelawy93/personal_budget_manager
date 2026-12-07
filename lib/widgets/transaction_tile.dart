import 'package:flutter/material.dart';

import '../core/context_ext.dart';
import '../core/format.dart';
import '../models/tx_view.dart';
import 'common.dart';

/// One transaction row: category icon, name, date, amount and an
/// income/expense indicator.
class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.view,
    this.onTap,
    this.onLongPress,
    this.showDate = true,
    this.subtitleOverride,
  });

  final TxView view;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool showDate;
  final String? subtitleOverride;

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final fin = context.fin;
    final lang = context.lang;
    final tx = view.tx;

    final parts = <String>[
      if (view.subcategory != null) view.subcategory!.nameFor(lang),
      if (showDate) f.dateTime(tx.transactionDate) else f.time(tx.transactionDate),
    ];
    final subtitle = subtitleOverride ?? parts.join(' • ');
    final color = view.isIncome ? fin.income : fin.expense;

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            CategoryAvatar(category: view.category),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    view.category.nameFor(lang),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant),
                  ),
                  if (tx.notes != null)
                    Text(
                      tx.notes!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.tt.bodySmall?.copyWith(
                        color: context.cs.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  view.isIncome ? Icons.south_west_rounded : Icons.north_east_rounded,
                  size: 16,
                  color: color,
                ),
                const SizedBox(width: 4),
                AmountText(
                  view.signedAmount,
                  signed: true,
                  style: context.tt.titleSmall!.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';

/// The dialog asking which number the next take carries, when the person skips ahead of the one
/// that would follow.
///
/// It answers the number typed, and refuses one that is not above [nextNumber]: the number only
/// goes up.
class OcptOnSetSkipTakeDialog extends StatefulWidget {
  /// The number the next take carries when nothing is skipped.
  final int nextNumber;

  /// Class constructor
  const OcptOnSetSkipTakeDialog({super.key, required this.nextNumber});

  /// Create the state owning the field of the number.
  @override
  State<OcptOnSetSkipTakeDialog> createState() => _OcptOnSetSkipTakeDialogState();

  /// Open the dialog and answer the number chosen, or null when it was dismissed.
  static Future<int?> show(BuildContext context, {required int nextNumber}) => showDialog<int>(
    context: context,
    builder: (context) => OcptOnSetSkipTakeDialog(nextNumber: nextNumber),
  );
}

/// The state of [OcptOnSetSkipTakeDialog]: the field of the number and the error it shows.
class _OcptOnSetSkipTakeDialogState extends State<OcptOnSetSkipTakeDialog> {
  /// The controller of the number's field, which starts on the number the next take already has.
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.nextNumber}',
  );

  /// Whether the number typed was refused, and the error is shown.
  bool _isInvalid = false;

  /// Release the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Build the dialog as an [AlertDialog].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return AlertDialog(
      title: Text(tr.onSetTakeSkipTitle),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: tr.onSetTakeSkipNumberLabel,
          errorText: _isInvalid ? tr.onSetTakeSkipInvalid(widget.nextNumber - 1) : null,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => globalGetIt().get<OcptRouterManager>().pop(),
          child: Text(tr.onSetCancelAction),
        ),
        FilledButton(onPressed: _submit, child: Text(tr.onSetTakeSkipAction)),
      ],
    );
  }

  /// Answer the number typed when it is above the next one, show the error otherwise.
  void _submit() {
    final number = int.tryParse(_controller.text);
    if (number == null || number < widget.nextNumber) {
      setState(() => _isInvalid = true);
      return;
    }

    globalGetIt().get<OcptRouterManager>().pop(number);
  }
}

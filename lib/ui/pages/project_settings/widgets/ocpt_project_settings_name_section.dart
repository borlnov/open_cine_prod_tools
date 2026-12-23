// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The project settings page's "Project name" section card: one text field holding the name the
/// project goes by, committed on submit or on losing focus.
///
/// The **first** card on the page: what a project is called is more fundamental than where its
/// file lives. The name is the team's, not this device's: [onNameChanged] writes it for every
/// device of a shared project, and the project file keeps the name it has on disk.
///
/// A field left blank goes back to [projectName] and reports nothing. Like every other section on
/// this page it only ever asks: the page decides what a committed name does.
class OcptProjectSettingsNameSection extends StatelessWidget {
  /// The name the project goes by now.
  final String projectName;

  /// How many times the page told the field what the project goes by: a write that did not go
  /// through changes the revision and not the name, and has the field go back to the name.
  final int projectNameRevision;

  /// Called with the name the user committed, which differs from [projectName] and is not blank.
  final ValueChanged<String> onNameChanged;

  /// Class constructor
  const OcptProjectSettingsNameSection({
    required this.projectName,
    required this.projectNameRevision,
    required this.onNameChanged,
    super.key,
  });

  /// Build the project settings name section as a [Card].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr.projectSettingsNameSectionTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            _OcptProjectSettingsNameField(
              projectName: projectName,
              projectNameRevision: projectNameRevision,
              onChanged: onNameChanged,
            ),
          ],
        ),
      ),
    );
  }
}

/// The name field itself: committed on submit or on focus loss, `OcptProjectSettingsMinimumRest`'s
/// own idiom, with the difference that a blank text is a reversion rather than a value.
///
/// What is typed and not yet committed when the page is left is committed on the way out
/// (`dispose`): the back button does not always take the focus away first, and a name typed and
/// lost would be the field's worst failure.
class _OcptProjectSettingsNameField extends StatefulWidget {
  /// The name the project goes by now.
  final String projectName;

  /// How many times the page told the field what the project goes by.
  final int projectNameRevision;

  /// Called with the name just committed.
  final ValueChanged<String> onChanged;

  /// Class constructor
  const _OcptProjectSettingsNameField({
    required this.projectName,
    required this.projectNameRevision,
    required this.onChanged,
  });

  /// Create the [_OcptProjectSettingsNameFieldState] holding the state of the name field.
  @override
  State<_OcptProjectSettingsNameField> createState() => _OcptProjectSettingsNameFieldState();
}

/// The state of [_OcptProjectSettingsNameField]: owns the controller and the
/// commit-on-submit-or-focus-loss idiom.
class _OcptProjectSettingsNameFieldState extends State<_OcptProjectSettingsNameField> {
  /// The field's own text controller, seeded with the project's name.
  late final TextEditingController _controller = TextEditingController(text: widget.projectName);

  /// The field's own focus node, committing the moment it loses focus.
  final FocusNode _focusNode = FocusNode();

  /// The name the project goes by as the page last told this field, which a commit is compared
  /// against: it is moved by the page and never by the field, so that a write that did not go
  /// through leaves it where it was.
  late String _lastName;

  /// The name this field last reported, which the field still shows until the page answers.
  String? _reportedName;

  /// Register [_onFocusChanged] as a listener of [_focusNode].
  @override
  void initState() {
    super.initState();
    _lastName = widget.projectName;
    _focusNode.addListener(_onFocusChanged);
  }

  /// Show the name the page tells the field, unless what is being typed is the person's own: a
  /// field that is not focused, still holds the name it stood for, or holds what it just reported
  /// follows the page, whether the page accepted the name or went back to the one that stands.
  @override
  void didUpdateWidget(covariant _OcptProjectSettingsNameField oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.projectName == widget.projectName &&
        oldWidget.projectNameRevision == widget.projectNameRevision) {
      return;
    }

    final text = _controller.text.trim();
    if (!_focusNode.hasFocus || text == _lastName || text == _reportedName) {
      _controller.text = widget.projectName;
    }
    _lastName = widget.projectName;
    _reportedName = null;
  }

  /// Build the project settings name field as a [TextField].
  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    focusNode: _focusNode,
    onSubmitted: (_) => _commit(),
    style: Theme.of(context).textTheme.bodyMedium,
    decoration: InputDecoration(isDense: true, labelText: Tr.of(context).projectSettingsNameLabel),
  );

  /// Commit the field's current text once it loses focus.
  void _onFocusChanged() {
    if (!_focusNode.hasFocus) {
      _commit();
    }
  }

  /// Report the trimmed text of the field as the project's new name when it is not blank and not
  /// the name already standing, and put the name that stands back in the field otherwise.
  void _commit() {
    final name = _controller.text.trim();

    if (name.isEmpty || name == _lastName) {
      _controller.text = _lastName;
      return;
    }

    if (name == _reportedName) {
      return;
    }

    _controller.text = name;
    _reportedName = name;
    widget.onChanged(name);
  }

  /// Commit what is typed and not yet committed, detach [_onFocusChanged] from [_focusNode], then
  /// dispose [_focusNode] and [_controller].
  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    final name = _controller.text.trim();
    if (name.isNotEmpty && name != _lastName && name != _reportedName) {
      widget.onChanged(name);
    }
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }
}

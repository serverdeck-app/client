import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class CustomTextEdit extends StatefulWidget {
  CustomTextEdit({
    super.key,
    required this.child,
    required this.onInsert,
    required this.onDelete,
    required this.onComposing,
    required this.onAction,
    required this.onKeyEvent,
    required this.focusNode,
    this.autofocus = false,
    this.readOnly = false,
    // this.initEditingState = TextEditingValue.empty,
    this.inputType = TextInputType.text,
    this.inputAction = TextInputAction.newline,
    this.keyboardAppearance = Brightness.light,
    this.deleteDetection = false,
  });

  final Widget child;

  final void Function(String) onInsert;

  final void Function() onDelete;

  final void Function(String?) onComposing;

  final void Function(TextInputAction) onAction;

  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;

  final FocusNode focusNode;

  final bool autofocus;

  final bool readOnly;

  final TextInputType inputType;

  final TextInputAction inputAction;

  final Brightness keyboardAppearance;

  final bool deleteDetection;

  @override
  CustomTextEditState createState() => CustomTextEditState();
}

class CustomTextEditState extends State<CustomTextEdit>
    with TextInputClient, DeltaTextInputClient {
  TextInputConnection? _connection;
  int _forwardedPrefixLength = 0;

  @override
  void initState() {
    widget.focusNode.addListener(_onFocusChange);
    super.initState();
  }

  @override
  void didUpdateWidget(CustomTextEdit oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.focusNode != oldWidget.focusNode) {
      oldWidget.focusNode.removeListener(_onFocusChange);
      widget.focusNode.addListener(_onFocusChange);
    }

    if (!_shouldCreateInputConnection) {
      _closeInputConnectionIfNeeded();
    } else {
      if (oldWidget.readOnly && widget.focusNode.hasFocus) {
        _openInputConnection();
      }
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChange);
    _closeInputConnectionIfNeeded();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onKeyEvent: _onKeyEvent,
      child: widget.child,
    );
  }

  bool get hasInputConnection => _connection != null && _connection!.attached;

  void requestKeyboard() {
    if (widget.focusNode.hasFocus) {
      _openInputConnection();
    } else {
      widget.focusNode.requestFocus();
    }
  }

  void closeKeyboard() {
    _closeInputConnectionIfNeeded();
  }

  void setEditingState(TextEditingValue value) {
    _currentEditingState = value;
    _forwardedPrefixLength = 0;
    _connection?.setEditingState(value);
  }

  void setEditableRect(Rect rect, Rect caretRect) {
    if (!hasInputConnection) {
      return;
    }

    _connection?.setEditableSizeAndTransform(
      rect.size,
      Matrix4.translationValues(0, 0, 0),
    );

    _connection?.setCaretRect(caretRect);
  }

  void _onFocusChange() {
    _openOrCloseInputConnectionIfNeeded();
  }

  KeyEventResult _onKeyEvent(FocusNode focusNode, KeyEvent event) {
    if (_currentEditingState.composing.isCollapsed) {
      return widget.onKeyEvent(focusNode, event);
    }

    return KeyEventResult.skipRemainingHandlers;
  }

  void _openOrCloseInputConnectionIfNeeded() {
    if (widget.focusNode.hasFocus && widget.focusNode.consumeKeyboardToken()) {
      _openInputConnection();
    } else if (!widget.focusNode.hasFocus) {
      _closeInputConnectionIfNeeded();
    }
  }

  bool get _shouldCreateInputConnection => kIsWeb || !widget.readOnly;

  bool get _usesWindowsTextInput =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  void _openInputConnection() {
    if (!_shouldCreateInputConnection) {
      return;
    }

    if (hasInputConnection) {
      _connection!.show();
    } else {
      final config = TextInputConfiguration(
        viewId: View.of(context).viewId,
        enableDeltaModel: _usesWindowsTextInput,
        inputType: widget.inputType,
        inputAction: widget.inputAction,
        keyboardAppearance: widget.keyboardAppearance,
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
      );

      _connection = TextInput.attach(this, config);

      _connection!.show();

      // setEditableRect(Rect.zero, Rect.zero);

      setEditingState(_initEditingState);
    }
  }

  void _closeInputConnectionIfNeeded() {
    _connection?.close();
    _connection = null;
    final wasComposing = !_currentEditingState.composing.isCollapsed;
    setEditingState(_initEditingState);
    if (wasComposing) {
      // Changing readOnly can close the connection during a widget update.
      scheduleMicrotask(() {
        if (mounted && _currentEditingState.composing.isCollapsed) {
          widget.onComposing(null);
        }
      });
    }
  }

  TextEditingValue get _initEditingState => widget.deleteDetection
      ? const TextEditingValue(
          text: '  ',
          selection: TextSelection.collapsed(offset: 2),
        )
      : const TextEditingValue(
          text: '',
          selection: TextSelection.collapsed(offset: 0),
        );

  late var _currentEditingState = _initEditingState.copyWith();

  @override
  TextEditingValue? get currentTextEditingValue {
    return _currentEditingState;
  }

  @override
  AutofillScope? get currentAutofillScope {
    return null;
  }

  @override
  void updateEditingValue(TextEditingValue value) {
    if (_applyEditingValue(value)) {
      _resetCommittedEditingState();
      _forwardedPrefixLength = 0;
    }
  }

  @override
  void updateEditingValueWithDeltas(List<TextEditingDelta> deltas) {
    var committed = false;
    for (final delta in deltas) {
      // The old text identifies whether this event saw the platform reset.
      if (delta.oldText == _initEditingState.text) _forwardedPrefixLength = 0;
      committed = _applyEditingValue(_applyDelta(delta));
    }
    if (committed) _resetCommittedEditingState();
  }

  TextEditingValue _applyDelta(TextEditingDelta delta) {
    final previous = _currentEditingState;
    final value = delta.apply(previous);
    if (!_usesWindowsTextInput || delta is! TextEditingDeltaInsertion) {
      return value;
    }

    final oldRange = previous.composing;
    final newRange = value.composing;
    // TextHook can report an insertion at the caret even though the Windows
    // model replaced the entire active draft with the inserted text.
    if (delta.oldText == previous.text &&
        !oldRange.isCollapsed &&
        newRange.isValid &&
        newRange.start == oldRange.start &&
        delta.insertionOffset >= oldRange.start &&
        delta.insertionOffset <= oldRange.end &&
        newRange.end < value.text.length &&
        newRange.end == newRange.start + delta.textInserted.length) {
      return value.copyWith(
        text: previous.text.replaceRange(
          oldRange.start,
          oldRange.end,
          delta.textInserted,
        ),
      );
    }
    return value;
  }

  bool _applyEditingValue(TextEditingValue value) {
    _currentEditingState = value;
    final text = value.text;
    final composing = value.composing;
    final initialLength = _initEditingState.text.length;
    final start = max(initialLength, _forwardedPrefixLength);
    final windowsTextInput = _usesWindowsTextInput;

    // A valid but empty range still belongs to the active Windows IME.
    if (!composing.isCollapsed || (windowsTextInput && composing.isValid)) {
      if (windowsTextInput) {
        // Windows IME can commit a prefix and start the next composition in
        // the same update. Only the range is still provisional.
        final end = composing.start;
        if (end > start) {
          _forwardedPrefixLength = end;
          widget.onInsert(text.substring(start, end));
        }
      }
      widget.onComposing(
          composing.isCollapsed ? null : composing.textInside(text));
      return false;
    }

    widget.onComposing(null);

    if (text.length < initialLength) {
      widget.onDelete();
    } else if (start < text.length) {
      widget.onInsert(text.substring(start));
    }
    _forwardedPrefixLength = text.length;
    return true;
  }

  void _resetCommittedEditingState() {
    final initial = _initEditingState;
    if (_currentEditingState.text != initial.text) {
      _currentEditingState = initial;
      _connection?.setEditingState(initial);
    }
  }

  @override
  void performAction(TextInputAction action) {
    // print('performAction $action');
    widget.onAction(action);
  }

  @override
  void updateFloatingCursor(RawFloatingCursorPoint point) {
    // print('updateFloatingCursor $point');
  }

  @override
  void showAutocorrectionPromptRect(int start, int end) {
    // print('showAutocorrectionPromptRect');
  }

  @override
  void connectionClosed() {
    // print('connectionClosed');
  }

  @override
  void performPrivateCommand(String action, Map<String, dynamic> data) {
    // print('performPrivateCommand $action');
  }

  @override
  void insertTextPlaceholder(Size size) {
    // print('insertTextPlaceholder');
  }

  @override
  void removeTextPlaceholder() {
    // print('removeTextPlaceholder');
  }

  @override
  void showToolbar() {
    // print('showToolbar');
  }
}

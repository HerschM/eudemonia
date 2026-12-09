import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'folder_parent_sheet.dart';
import 'folder_style_sheet.dart';
import 'folder_texts.dart';

/// Bottom sheet that adds a folder ([folder] null) or edits one: the folder it is inside (`Inside`,
/// `folder_parent_field`, opening [FolderParentSheet]), name, description, default style, Save,
/// and Delete. A folder that holds folders stays at the top level: its `Inside` cannot be changed
/// and a line says why. A new folder whose style was not picked by hand takes the default style of
/// the folder it is put inside. [uncategorizedFolderName] shows its name and description
/// read-only and has no `Inside`; its default style is saved as soon as it is picked. Why a change
/// was refused shows inline.
///
/// A new folder's first Save with an empty description does not save: it asks under the field for a
/// few keywords, and a second Save keeps the description empty (it becomes `Thoughts about <name>.`);
/// typing in the description withdraws the ask (user decision 2026-12-09, `fold-keywords`, FR11.41).
/// Before, it was saved at once. A folder that exists is never asked.
class FolderEditorSheet extends ConsumerStatefulWidget {
  final FolderDefinition? folder;

  const FolderEditorSheet({super.key, this.folder});

  /// Opens the editor as a bottom sheet: for a new folder when [folder] is null. Settings' `Add
  /// folder` and the folder panel's `+` open the same one.
  static Future<void> show(BuildContext context, {FolderDefinition? folder}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppColors.modalRadius)),
      ),
      builder: (_) => FolderEditorSheet(folder: folder),
    );
  }

  @override
  ConsumerState<FolderEditorSheet> createState() => _FolderEditorSheetState();
}

class _FolderEditorSheetState extends ConsumerState<FolderEditorSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.folder?.name ?? '');
  late final TextEditingController _description =
      TextEditingController(text: widget.folder?.description ?? '');

  /// The folder's name as stored now; changes once a rename has succeeded.
  late String _currentName = widget.folder?.name ?? '';

  /// The default style picked, and the one stored now.
  late String _style = widget.folder?.defaultStyleId ?? defaultNoteStyleId;
  late String _savedStyle = widget.folder?.defaultStyleId ?? defaultNoteStyleId;

  /// Whether the default style was picked by hand here.
  bool _styleTouched = false;

  /// The folder this one is inside, as picked and as stored now; null is the top level.
  late String? _parent = widget.folder?.parent;
  late String? _savedParent = widget.folder?.parent;
  String? _error;
  bool _busy = false;

  /// Whether the first Save of this new folder found the description empty and asked for keywords;
  /// the next Save then goes through.
  bool _askedForKeywords = false;

  bool get _isNew => widget.folder == null;
  bool get _isProtected => widget.folder?.name == uncategorizedFolderName;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  /// Same whitespace rule the folder store applies.
  static String _clean(String text) => text.trim().replaceAll(RegExp(r'\s+'), ' ');

  Future<void> _save() async {
    if (_isNew && !_askedForKeywords && _clean(_description.text).isEmpty) {
      setState(() {
        _askedForKeywords = true;
        _error = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final folders = ref.read(foldersProvider.notifier);
    var change = FolderChange.done;
    if (_isNew) {
      change = await folders.add(_name.text, _description.text, defaultStyleId: _style, parent: _parent);
    } else {
      if (_clean(_name.text) != _currentName) {
        change = await folders.rename(_currentName, _name.text);
        if (change == FolderChange.done) _currentName = _clean(_name.text);
      }
      if (change == FolderChange.done && _parent != _savedParent) {
        change = await folders.setParent(_currentName, _parent);
        if (change == FolderChange.done) _savedParent = _parent;
      }
      if (change == FolderChange.done && _clean(_description.text) != _clean(widget.folder!.description)) {
        change = await folders.updateDescription(_currentName, _description.text);
      }
      if (change == FolderChange.done && _style != _savedStyle) {
        change = await folders.updateDefaultStyle(_currentName, _style);
        if (change == FolderChange.done) _savedStyle = _style;
      }
    }
    if (!mounted) return;
    if (change == FolderChange.done) {
      Navigator.pop(context);
    } else {
      setState(() {
        _busy = false;
        _error = folderChangeMessage(change);
      });
    }
  }

  /// Uncategorized has no Save: its style is stored when picked.
  Future<void> _saveProtectedStyle(String styleId) async {
    setState(() {
      _style = styleId;
      _error = null;
    });
    final change = await ref.read(foldersProvider.notifier).updateDefaultStyle(_currentName, styleId);
    if (!mounted) return;
    setState(() {
      if (change == FolderChange.done) {
        _savedStyle = styleId;
      } else {
        _error = folderChangeMessage(change);
      }
    });
  }

  Future<void> _delete() async {
    final hasFolders = ref.read(foldersProvider).any((f) => f.parent == _currentName);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        title: const Text('Delete folder?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        content: Text(deleteFolderMessage(_currentName, hasFolders: hasFolders),
            style: const TextStyle(fontSize: 14, color: AppColors.textSecondary)),
        actions: [
          TextButton(
            key: const Key('folder_delete_cancel'),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const Key('folder_delete_confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: AppColors.accentError)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final change = await ref.read(foldersProvider.notifier).remove(_currentName);
    if (!mounted) return;
    if (change == FolderChange.done) {
      Navigator.pop(context);
    } else {
      setState(() {
        _busy = false;
        _error = folderChangeMessage(change);
      });
    }
  }

  /// The field's name is a caption above it (see [_caption]), never a floating label that sits on
  /// the border.
  InputDecoration _decoration({String? hint}) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: AppColors.textTertiary),
        counterStyle: const TextStyle(color: AppColors.textTertiary),
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppColors.buttonRadius),
          borderSide: const BorderSide(color: AppColors.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppColors.buttonRadius),
          borderSide: const BorderSide(color: AppColors.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppColors.buttonRadius),
          borderSide: const BorderSide(color: AppColors.accentAction),
        ),
      );

  /// The name of a field, above it.
  Widget _caption(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
        ),
      );

  Future<void> _chooseStyle() async {
    final id = await FolderStyleSheet.show(context, selectedId: _style);
    if (id == null || id == _style || !mounted) return;
    if (_isProtected) {
      await _saveProtectedStyle(id);
    } else {
      setState(() {
        _style = id;
        _styleTouched = true;
      });
    }
  }

  Future<void> _chooseParent(List<String> candidates) async {
    final choice = await FolderParentSheet.show(context, selected: _parent, candidates: candidates);
    if (choice == null || choice.parent == _parent || !mounted) return;
    setState(() {
      _parent = choice.parent;
      // A new folder takes the default style of the folder it is put inside, until one is picked by hand.
      if (_isNew && !_styleTouched) {
        _style = choice.parent == null
            ? defaultNoteStyleId
            : folderDefaultStyle(ref.read(foldersProvider), choice.parent!);
      }
    });
  }

  /// The folder this one is inside as a tappable field: its name, or `None (top level)`, and a
  /// chevron. Tapping opens [FolderParentSheet] with the top-level folders that can hold it. A
  /// folder that holds folders cannot go inside another: the field is dimmed, does nothing, and a
  /// line under it says why.
  Widget _parentField(List<FolderDefinition> folders) {
    final locked = !_isNew && folders.any((f) => f.parent == _currentName);
    final candidates = [
      for (final f in folders)
        if (f.parent == null && f.name != uncategorizedFolderName && (_isNew || f.name != _currentName)) f.name,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppColors.buttonRadius),
            side: const BorderSide(color: AppColors.borderSubtle),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('folder_parent_field'),
            onTap: _busy || locked ? null : () => _chooseParent(candidates),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _parent ?? folderTopLevelLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: locked ? AppColors.textTertiary : AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.unfold_more, size: 20, color: locked ? AppColors.textTertiary : AppColors.textSecondary),
                ],
              ),
            ),
          ),
        ),
        if (locked)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(
              folderParentLockedNote,
              key: Key('folder_parent_locked_note'),
              style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.textSecondary),
            ),
          ),
      ],
    );
  }

  /// The chosen style as a tappable field: its name, its description under it and a chevron.
  /// Tapping opens [FolderStyleSheet].
  Widget _styleField() {
    final description =
        _style == originalWordsStyleId ? originalWordsDescription : noteStyleById(_style).description;
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppColors.buttonRadius),
        side: const BorderSide(color: AppColors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('folder_style_field'),
        onTap: _busy ? null : _chooseStyle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      noteStyleLabel(_style),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(description, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.unfold_more, size: 20, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _errorText() => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 4),
        child: Text(
          _error!,
          key: const Key('folder_error_text'),
          style: const TextStyle(fontSize: 13, color: AppColors.accentError),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final folders = ref.watch(foldersProvider);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isNew ? 'New folder' : (_isProtected ? widget.folder!.name : 'Edit folder'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                  ),
                ),
                IconButton(
                  key: const Key('folder_editor_close'),
                  icon: const Icon(Icons.close, color: AppColors.textSecondary),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_isProtected) ...[
              Text(
                widget.folder!.description,
                key: const Key('folder_readonly_description'),
                style: const TextStyle(fontSize: 14, height: 1.4, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 12),
              const Text(
                uncategorizedNote,
                key: Key('folder_protected_note'),
                style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              _caption('Default style'),
              _styleField(),
              if (_error != null) _errorText(),
            ] else ...[
              _caption(folderParentCaption),
              _parentField(folders),
              const SizedBox(height: 16),
              _caption('Name'),
              TextField(
                key: const Key('folder_name_field'),
                controller: _name,
                maxLength: maxFolderNameLength,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: _decoration(),
              ),
              const SizedBox(height: 16),
              _caption('Description'),
              TextField(
                key: const Key('folder_description_field'),
                controller: _description,
                maxLength: maxFolderDescriptionLength,
                minLines: 3,
                maxLines: 6,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: _decoration(hint: folderDescriptionHint),
                // Typing withdraws the ask for keywords and the pending second Save.
                onChanged: (_) {
                  if (_askedForKeywords) setState(() => _askedForKeywords = false);
                },
              ),
              if (_askedForKeywords)
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 2, 4, 4),
                  child: Text(
                    folderDescriptionAsk,
                    key: Key('folder_description_ask'),
                    style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.accentWarning),
                  ),
                ),
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 2, 4, 0),
                child: Text(
                  folderDescriptionHelp,
                  key: Key('folder_description_help'),
                  style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.textSecondary),
                ),
              ),
              const SizedBox(height: 16),
              _caption('Default style'),
              _styleField(),
              if (_error != null) _errorText(),
              const SizedBox(height: 16),
              ElevatedButton(
                key: const Key('folder_save_button'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentAction,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppColors.buttonRadius)),
                ),
                onPressed: _busy ? null : _save,
                child: const Text('Save',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.onAccent)),
              ),
              if (!_isNew) ...[
                const SizedBox(height: 8),
                TextButton(
                  key: const Key('folder_delete_button'),
                  onPressed: _busy ? null : _delete,
                  child: const Text('Delete folder', style: TextStyle(color: AppColors.accentError)),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

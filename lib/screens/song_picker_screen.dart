import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';

import '../models/track.dart';
import '../theme/mouzika_tokens.dart';

class SongPickerScreen extends StatefulWidget {
  const SongPickerScreen({super.key});

  @override
  State<SongPickerScreen> createState() => _SongPickerScreenState();
}

class _SongPickerScreenState extends State<SongPickerScreen> {
  List<File> _songs = [];
  final Set<String> _selectedPaths = {};
  bool _isLoading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _loadSongs();
  }

  Future<void> _loadSongs() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
    });
    try {
      final directory = await getApplicationDocumentsDirectory();
      final musicDir = Directory('${directory.path}/mp3s');
      final files =
          await musicDir.exists()
              ? musicDir
                  .listSync()
                  .where(
                    (file) =>
                        file is File &&
                        RegExp(r'\.(mp3|m4a)$', caseSensitive: false).hasMatch(file.path),
                  )
                  .cast<File>()
                  .toList()
              : <File>[];
      if (!mounted) return;
      setState(() {
        _songs = files;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _hasError = true;
        _isLoading = false;
      });
    }
  }

  void _toggleSelection(String path) {
    setState(() {
      if (_selectedPaths.contains(path)) {
        _selectedPaths.remove(path);
      } else {
        _selectedPaths.add(path);
      }
    });
  }

  void _submitSelection() {
    Navigator.pop(context, _selectedPaths.toList());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tracks = Hive.box<Track>('tracks').values;
    final titles = {for (final track in tracks) track.mp3Path: track.title};
    final selectedCount = _selectedPaths.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Select songs'),
        actions: [
          TextButton.icon(
            onPressed: selectedCount == 0 ? null : _submitSelection,
            icon: const Icon(Icons.check_rounded),
            label: Text('Add ($selectedCount)'),
          ),
        ],
      ),
      body:
          _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _hasError
              ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(MouzikaTokens.space6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.folder_off_outlined, size: 40),
                      const SizedBox(height: MouzikaTokens.space3),
                      Text(
                        'Could not load downloaded songs.',
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: MouzikaTokens.space3),
                      OutlinedButton.icon(
                        onPressed: _loadSongs,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              )
              : _songs.isEmpty
              ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(MouzikaTokens.space6),
                  child: Text(
                    'No downloaded songs yet. Download tracks from Search first.',
                    style: theme.textTheme.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                ),
              )
              : Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: MouzikaTokens.space4,
                      vertical: MouzikaTokens.space2,
                    ),
                    color: theme.colorScheme.secondary,
                    child: Text(
                      '$selectedCount selected',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.onSecondary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: _songs.length,
                      itemBuilder: (context, index) {
                        final file = _songs[index];
                        final fileName =
                            titles[file.path] ?? file.uri.pathSegments.last;
                        final selected = _selectedPaths.contains(file.path);
                        return Container(
                          margin: const EdgeInsets.fromLTRB(
                            MouzikaTokens.space4,
                            MouzikaTokens.space2,
                            MouzikaTokens.space4,
                            0,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            border: Border.all(
                              color:
                                  selected
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.onSurface,
                              width:
                                  selected
                                      ? MouzikaTokens.borderEmphasis
                                      : MouzikaTokens.border,
                            ),
                          ),
                          child: CheckboxListTile(
                            value: selected,
                            onChanged: (_) => _toggleSelection(file.path),
                            title: Text(
                              fileName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            secondary: const Icon(Icons.music_note_rounded),
                            controlAffinity: ListTileControlAffinity.leading,
                            selected: selected,
                            selectedTileColor: theme.colorScheme.secondary,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
    );
  }
}

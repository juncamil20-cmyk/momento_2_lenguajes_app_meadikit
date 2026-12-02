import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/media_widgets.dart';
import '../../../data/models/media_project.dart';
import '../../../data/models/media_resource.dart';
import '../../../services/google_drive_service.dart';

class ProjectDriveUploadScreen extends StatefulWidget {
  const ProjectDriveUploadScreen({
    super.key,
    required this.project,
    required this.resources,
  });

  final MediaProject project;
  final List<MediaResource> resources;

  @override
  State<ProjectDriveUploadScreen> createState() =>
      _ProjectDriveUploadScreenState();
}

class _ProjectDriveUploadScreenState extends State<ProjectDriveUploadScreen> {
  final Set<int> _selectedIds = {};
  int _completed = 0;
  bool _uploading = false;
  String? _error;

  int _projectBytesAfterSelection(Set<int> selectedIds) => widget.resources
      .where(
        (resource) =>
            selectedIds.contains(resource.id) ||
            (resource.driveFileId != null &&
                !selectedIds.contains(resource.id)),
      )
      .fold(0, (sum, resource) => sum + resource.fileSize);

  int get _projectDriveBytes => _projectBytesAfterSelection(_selectedIds);

  List<MediaResource> get _selectedResources => widget.resources
      .where((resource) => _selectedIds.contains(resource.id))
      .toList();

  void _toggle(MediaResource resource, bool selected) {
    final id = resource.id;
    if (id == null) return;
    final nextSelection = Set<int>.of(_selectedIds);
    if (selected) {
      nextSelection.add(id);
    } else {
      nextSelection.remove(id);
    }
    setState(() {
      if (selected) {
        if (_projectBytesAfterSelection(nextSelection) <=
            GoogleDriveService.maxProjectUploadBytes) {
          _selectedIds
            ..clear()
            ..addAll(nextSelection);
          _error = null;
        } else {
          _error = 'La selección no puede superar los 50 MB.';
        }
      } else {
        _selectedIds
          ..clear()
          ..addAll(nextSelection);
        _error = null;
      }
    });
  }

  Future<void> _upload() async {
    final resources = _selectedResources;
    if (resources.isEmpty || _uploading) return;
    setState(() {
      _uploading = true;
      _completed = 0;
      _error = null;
    });
    try {
      await GoogleDriveService.instance.uploadProjectResources(
        project: widget.project,
        resources: resources,
        onProgress: (completed, _) {
          if (mounted) setState(() => _completed = completed);
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _uploading = false;
          _error = 'La subida se detuvo. Puedes reintentar: $error';
        });
      }
    }
  }

  Future<void> _createFolderOnly() async {
    if (_uploading) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      await GoogleDriveService.instance.syncProjectFolder(widget.project);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _uploading = false;
          _error = 'No se pudo crear la carpeta: $error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: MediaAppBar(
      title: 'RECURSOS PARA DRIVE',
      onBack: () => Navigator.pop(context),
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
              children: [
                PageHeading(
                  kicker: 'Google Drive / ${widget.project.name}',
                  title: 'Elegir recursos',
                  description: 'Se creará o actualizará la carpeta del proyecto y se subirán los recursos que selecciones.',
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  color: AppColors.surface,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TAMAÑO TOTAL SELECCIONADO',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 9,
                          letterSpacing: .7,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${formatBytes(_projectDriveBytes)} / ${formatBytes(GoogleDriveService.maxProjectUploadBytes)}',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value:
                            _projectDriveBytes /
                            GoogleDriveService.maxProjectUploadBytes,
                        color: AppColors.orange,
                        backgroundColor: AppColors.surfaceRaised,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'El total incluye los recursos que ya están en Drive. Para liberar espacio, elimina esos archivos de Drive antes de continuar.',
                        style: TextStyle(color: AppColors.muted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const SectionLabel('Selecciona los recursos que quieres subir'),
                const SizedBox(height: 8),
                if (widget.resources.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Este proyecto todavía no tiene recursos.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted),
                    ),
                  )
                else
                  ...widget.resources.map((resource) {
                    final id = resource.id;
                    final selected = id != null && _selectedIds.contains(id);
                    final tooLarge =
                        resource.fileSize >
                        GoogleDriveService.maxProjectUploadBytes;
                    return Card(
                      color: AppColors.surface,
                      margin: const EdgeInsets.only(bottom: 7),
                      child: CheckboxListTile(
                        value: selected,
                        onChanged: _uploading || tooLarge
                            ? null
                            : (value) => _toggle(resource, value ?? false),
                        activeColor: AppColors.orange,
                        title: Text(
                          resource.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${resource.originalFileName} · ${resource.driveFileId == null ? 'Aún no está en Drive' : 'Ya está en Drive; se actualizará'}${tooLarge ? ' · Supera 50 MB' : ''}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        secondary: Text(
                          formatBytes(resource.fileSize),
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    );
                  }),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_uploading) ...[
                  Text(
                    'Subiendo recurso $_completed de ${_selectedIds.length}…',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 8),
                ],
                ElevatedButton.icon(
                  onPressed: _uploading
                      ? null
                      : _selectedIds.isEmpty
                      ? _createFolderOnly
                      : _upload,
                  icon: _uploading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.background,
                          ),
                        )
                      : const Icon(Icons.cloud_upload_outlined),
                  label: Text(
                    _uploading
                        ? 'SUBIENDO…'
                        : _selectedIds.isEmpty
                        ? 'CREAR CARPETA EN DRIVE'
                        : 'SUBIR SELECCIÓN A DRIVE',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

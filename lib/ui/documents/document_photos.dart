// Fotos de un documento en su detalle: miniaturas, agregar (como mucho
// kMaxPhotosPerReminder), visor con zoom y borrado con confirmación. No son
// montos: el ojito no las oculta. Por ahora no se exportan ni se comparten.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../remi_controller.dart';
import '../sync/sync_controller.dart' show UserMessageException;
import '../widgets/common.dart';
import 'photo_source.dart';

class DocumentPhotos extends StatefulWidget {
  const DocumentPhotos({super.key, required this.reminder});

  final Reminder reminder;

  @override
  State<DocumentPhotos> createState() => _DocumentPhotosState();
}

class _DocumentPhotosState extends State<DocumentPhotos> {
  StreamSubscription<List<Attachment>>? _sub;
  RemiController? _controller;
  List<Attachment> _photos = const [];
  bool _busy = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = RemiScope.of(context);
    if (identical(c, _controller)) return;
    _controller = c;
    _sub?.cancel();
    _sub = c.watchAttachments(widget.reminder.id)?.listen(
      (list) {
        if (mounted) setState(() => _photos = list);
      },
      onError: (Object _) {
        if (mounted) setState(() => _error = 'No se pudieron leer las fotos.');
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<DocumentPhotoOrigin?> _chooseOrigin(List<DocumentPhotoOrigin> origins) async {
    if (origins.length == 1) return origins.single;
    return showModalBottomSheet<DocumentPhotoOrigin>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final o in origins)
              ListTile(
                minTileHeight: 56,
                title: Text(o.label, style: Theme.of(ctx).textTheme.titleMedium),
                onTap: () => Navigator.of(ctx).pop(o),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _add() async {
    final c = _controller!;
    final source = c.documentPhotos;
    if (source == null || _busy || c.isDisposed) return;
    final id = widget.reminder.id;
    final origin = await _chooseOrigin(source.origins);
    if (origin == null || !mounted || c.isDisposed) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      // La cámara o el selector mandan Remi a segundo plano: sin la pausa se
      // bloquea.
      final picked = await c.unlocked(() => source.pick(origin));
      if (picked != null) {
        if (c.isDisposed) {
          await source.discard(picked);
          return;
        }
        final bytes = await source.prepare(picked);
        if (c.isDisposed) return;
        await c.addAttachment(id, bytes);
      }
    } on UserMessageException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'No se pudo guardar la foto.';
    }
    if (!mounted || c.isDisposed) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  void _view(int index) {
    final c = _controller!;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PhotoViewer(controller: c, reminderId: widget.reminder.id, initialId: _photos[index].id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final muted = t.bodyMedium!.copyWith(color: RemiColors.muted);
    // Otros tipos solo muestran la sección si ya tienen fotos.
    if (widget.reminder.type != ReminderType.documento && _photos.isEmpty) return const SizedBox.shrink();
    final full = _photos.length >= kMaxPhotosPerReminder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupHeader('Fotos', count: _photos.length),
        if (_photos.isEmpty) Text('Todavía no hay fotos. Se guardan cifradas dentro de Remi.', style: muted),
        if (_photos.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _photos.length; i++)
                Semantics(
                  container: true,
                  button: true,
                  image: true,
                  label: 'Foto ${i + 1} de ${_photos.length}. Ver',
                  excludeSemantics: true,
                  onTap: () => _view(i),
                  child: InkWell(
                    onTap: () => _view(i),
                    child: Container(
                      width: 84,
                      height: 84,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: RemiColors.panelLow,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: RemiColors.line),
                      ),
                      child: Image.memory(
                        _photos[i].bytes,
                        key: ValueKey(_photos[i].id),
                        fit: BoxFit.cover,
                        cacheWidth: 252,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const Center(child: RemiIcon(RemiGlyph.doc)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 8),
        if (_busy) ...[
          Semantics(liveRegion: true, child: Text('Preparando la foto…', style: muted)),
          const SizedBox(height: 6),
          const LinearProgressIndicator(),
        ] else if (c.documentPhotos != null)
          Align(
            alignment: Alignment.centerLeft,
            child: full
                ? Text('Máximo $kMaxPhotosPerReminder fotos. Borra una para agregar otra.', style: muted)
                : OutlinedButton.icon(
                    onPressed: _add,
                    style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                    icon: const RemiIcon(RemiGlyph.plus, size: 18),
                    label: const Text('Agregar foto'),
                  ),
          ),
        if (_error != null) ...[
          const SizedBox(height: 6),
          Semantics(
            liveRegion: true,
            child: Text(_error!, style: t.bodyMedium!.copyWith(color: RemiColors.redText)),
          ),
        ],
      ],
    );
  }
}

/// Foto a pantalla completa, con zoom (pellizco o rueda) y borrado.
class PhotoViewer extends StatefulWidget {
  const PhotoViewer({super.key, required this.controller, required this.reminderId, required this.initialId});

  final RemiController controller;
  final String reminderId;
  final String initialId;

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  StreamSubscription<List<Attachment>>? _sub;
  final _zoom = TransformationController();
  final Set<MemoryImage> _shown = {};
  List<Attachment> _photos = const [];
  late String _id = widget.initialId;

  @override
  void initState() {
    super.initState();
    _sub = widget.controller.watchAttachments(widget.reminderId)?.listen((list) {
      if (mounted) setState(() => _photos = list);
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    _zoom.dispose();
    // La foto decodificada no se queda en la memoria de imágenes.
    for (final image in _shown) {
      image.evict();
    }
    super.dispose();
  }

  void _go(int index) => setState(() {
    _id = _photos[index].id;
    _zoom.value = Matrix4.identity();
  });

  Future<void> _delete(Attachment photo) async {
    final c = widget.controller;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('Borrar foto', style: Theme.of(ctx).textTheme.headlineSmall),
        content: Text(
          '¿Borrar esta foto? No se puede deshacer. También se borrará en el otro dispositivo al sincronizar.',
          style: Theme.of(ctx).textTheme.bodyLarge,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Borrar foto')),
        ],
      ),
    );
    if (ok != true || !mounted || c.isDisposed) return;
    try {
      await c.deleteAttachment(photo.id);
      if (mounted && !c.isDisposed) Navigator.of(context).pop();
    } catch (_) {
      if (mounted && !c.isDisposed) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo borrar la foto.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    var index = _photos.indexWhere((p) => p.id == _id);
    if (index < 0) index = 0;
    final photo = _photos.isEmpty ? null : _photos[index];
    MemoryImage? image;
    if (photo != null) {
      image = MemoryImage(photo.bytes);
      _shown.add(image);
    }
    return Scaffold(
      backgroundColor: RemiColors.bg,
      appBar: AppBar(
        backgroundColor: RemiColors.panelLow,
        leading: IconButton(
          tooltip: 'Cerrar foto',
          onPressed: () => Navigator.of(context).pop(),
          icon: const RemiIcon(RemiGlyph.close),
        ),
        title: Text(photo == null ? 'Foto' : 'Foto ${index + 1} de ${_photos.length}'),
        actions: [
          if (_photos.length > 1) ...[
            IconButton(
              tooltip: 'Foto anterior',
              onPressed: index == 0 ? null : () => _go(index - 1),
              icon: const RemiIcon(RemiGlyph.back),
            ),
            IconButton(
              tooltip: 'Foto siguiente',
              onPressed: index == _photos.length - 1 ? null : () => _go(index + 1),
              icon: const RotatedBox(quarterTurns: 2, child: RemiIcon(RemiGlyph.back)),
            ),
          ],
          if (photo != null)
            IconButton(
              tooltip: 'Borrar foto',
              onPressed: () => _delete(photo),
              icon: const RemiIcon(RemiGlyph.trash, color: RemiColors.redText),
            ),
        ],
      ),
      body: image == null
          ? const Center(child: EmptyNote('No hay ninguna foto.'))
          : InteractiveViewer(
              transformationController: _zoom,
              minScale: 1,
              maxScale: 6,
              child: Center(
                child: Semantics(
                  image: true,
                  label: 'Foto del documento. Pellizca para ampliar',
                  child: Image(
                    image: image,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const EmptyNote('No se pudo mostrar la foto.'),
                  ),
                ),
              ),
            ),
    );
  }
}

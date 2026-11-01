import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../trusted/trusted_widgets.dart';

const int kMaxPhotoBytes = 2 * 1024 * 1024;

String? sniffMime(Uint8List b) {
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return 'image/jpeg';
  if (b.length >= 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'image/png';
  if (b.length >= 12 && b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 &&
      b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50) {
    return 'image/webp';
  }
  return null;
}

/// Holds the signed-in user's photo for the whole app run.
class ProfilePhotoStore extends ChangeNotifier {
  ProfilePhotoStore._();
  static final ProfilePhotoStore instance = ProfilePhotoStore._();

  Uint8List? bytes;
  bool busy = false;
  bool _loaded = false, _loading = false;
  String? _owner;

  /// Starts a load if needed. A different signed-in user always starts from a clean slate.
  void ensureLoadedFor(String? userId) {
    if (userId != _owner) {
      _owner = userId;
      bytes = null;
      _loaded = false;
    }
    if (userId != null && !_loaded && !_loading) load();
  }

  Future<void> load() async {
    _loading = true;
    try {
      final r = await ApiService.instance.dio.get<List<int>>(
        '/api/account/photo',
        options: Options(responseType: ResponseType.bytes),
      );
      if (r.statusCode == 200 && r.data != null) {
        bytes = Uint8List.fromList(r.data!);
        _loaded = true;
      } else if (r.statusCode == 404) {
        bytes = null;
        _loaded = true;
      }
    } catch (_) {
      // offline: initials are shown, and a later screen visit retries
    }
    _loading = false;
    notifyListeners();
  }

  /// Returns an error message, or null on success.
  Future<String?> upload(Uint8List data) async {
    final mime = sniffMime(data);
    if (mime == null) return 'Please choose a JPEG, PNG or WebP image.';
    if (data.length > kMaxPhotoBytes) return 'That photo is too large (max 2 MB).';
    busy = true;
    notifyListeners();
    try {
      final r = await ApiService.instance.dio.put(
        '/api/account/photo',
        data: Stream.fromIterable(<List<int>>[data]),
        options: Options(contentType: mime, headers: {Headers.contentLengthHeader: data.length}),
      );
      if ((r.statusCode ?? 0) >= 400) {
        final b = r.data;
        return b is Map && b['error'] != null ? '${b['error']}' : 'Could not upload the photo.';
      }
      bytes = data;
      _loaded = true;
      return null;
    } on DioException {
      return 'Could not reach the server. Check your connection and try again.';
    } catch (_) {
      return 'Could not upload the photo.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<String?> remove() async {
    busy = true;
    notifyListeners();
    try {
      final r = await ApiService.instance.dio.delete('/api/account/photo');
      if ((r.statusCode ?? 0) >= 400) return 'Could not remove the photo.';
      bytes = null;
      _loaded = true;
      return null;
    } on DioException {
      return 'Could not reach the server. Check your connection and try again.';
    } catch (_) {
      return 'Could not remove the photo.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}

String? _uid(BuildContext c) => c.read<AuthProvider>().user?.id;

/// Drop-in replacement for CircleAvatar: shows the photo if there is one, otherwise [child] (the initials).
class PhotoAvatar extends StatefulWidget {
  const PhotoAvatar({super.key, this.radius, this.backgroundColor, this.child});
  final double? radius;
  final Color? backgroundColor;
  final Widget? child;
  @override
  State<PhotoAvatar> createState() => _PhotoAvatarState();
}

class _PhotoAvatarState extends State<PhotoAvatar> {
  @override
  void initState() {
    super.initState();
    ProfilePhotoStore.instance.ensureLoadedFor(_uid(context));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ProfilePhotoStore.instance,
        builder: (context, _) {
          final b = ProfilePhotoStore.instance.bytes;
          return CircleAvatar(
            radius: widget.radius,
            backgroundColor: widget.backgroundColor,
            backgroundImage: b == null ? null : MemoryImage(b),
            child: b == null ? widget.child : null,
          );
        },
      );
}

/// Large avatar with a camera badge. Tap to take, choose or remove a photo.
class PhotoEditor extends StatefulWidget {
  const PhotoEditor({super.key});
  @override
  State<PhotoEditor> createState() => _PhotoEditorState();
}

class _PhotoEditorState extends State<PhotoEditor> {
  @override
  void initState() {
    super.initState();
    ProfilePhotoStore.instance.ensureLoadedFor(_uid(context));
  }

  Future<void> _choose() async {
    final store = ProfilePhotoStore.instance;
    if (store.busy) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (!kIsWeb)
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.pop(ctx, 'gallery'),
          ),
          if (store.bytes != null)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('Remove photo', style: TextStyle(color: Colors.red)),
              onTap: () => Navigator.pop(ctx, 'remove'),
            ),
        ]),
      ),
    );
    if (action == null) return;
    String? err;
    if (action == 'remove') {
      err = await store.remove();
    } else {
      try {
        final f = await ImagePicker().pickImage(
          source: action == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 800,
          maxHeight: 800,
          imageQuality: 85,
        );
        if (f == null) return;
        err = await store.upload(await f.readAsBytes());
      } catch (_) {
        err = 'Could not open the camera or gallery. Check the app\'s permissions in Android settings.';
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(err ?? (action == 'remove' ? 'Photo removed' : 'Profile photo updated')),
      backgroundColor: err != null ? Theme.of(context).colorScheme.error : null,
      behavior: SnackBarBehavior.floating,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final name = context.watch<AuthProvider>().user?.name ?? '';
    return ListenableBuilder(
      listenable: ProfilePhotoStore.instance,
      builder: (context, _) {
        final store = ProfilePhotoStore.instance;
        return Column(children: [
          GestureDetector(
            onTap: _choose,
            child: Stack(alignment: Alignment.center, children: [
              PhotoAvatar(
                radius: 56,
                backgroundColor: kViolet.withValues(alpha: 0.3),
                child: Text(initialsOf(name), style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold)),
              ),
              if (store.busy)
                const SizedBox(width: 112, height: 112, child: CircularProgressIndicator(strokeWidth: 3)),
              Positioned(
                right: 0,
                bottom: 0,
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: kViolet,
                  child: const Icon(Icons.photo_camera, size: 18, color: Colors.white),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: store.busy ? null : _choose, child: Text(store.bytes == null ? 'Add photo' : 'Change photo')),
          const SizedBox(height: 8),
        ]);
      },
    );
  }
}
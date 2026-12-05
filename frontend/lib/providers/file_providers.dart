import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/file_access.dart';

/// How the app chooses a file to upload, and saves one it downloaded.
///
/// Overridden once, where the app starts, with the platform's own chooser; a
/// test overrides it with one that answers from memory. The default is the
/// implementation that cannot do either and says so, so a build with no
/// chooser wired in fails with a sentence rather than doing nothing.
final fileAccessProvider = Provider<FileAccess>((ref) => const NoFileAccess());

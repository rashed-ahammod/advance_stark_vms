import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../repositories/api_exception.dart';

/// How a finished action reports itself.
///
/// A toast, not a banner in the page: the result of pressing a button belongs
/// next to the press, and the list underneath has already changed to show it.
///
/// Failures carry the server's own sentence. The backend writes these to be
/// read - "Driver 'Rahim Uddin' has a licence that expired on 2026-03-01 and
/// cannot be assigned to a vehicle" - and replacing that with "Action failed"
/// would throw away the only part the reader can act on.
void showFailure(BuildContext context, Object error, {String? whileDoing}) {
  final message = error is ApiException
      ? error.message
      : 'Something went wrong${whileDoing == null ? '' : ' while $whileDoing'}.';

  ShadToaster.of(context).show(
    ShadToast.destructive(
      title: Text(whileDoing == null ? 'That did not work' : 'Could not $whileDoing'),
      description: Text(message),
    ),
  );
}

/// Something went wrong on this side, not at the server.
///
/// Separate from [showFailure] so that "this build has no way to save a file"
/// is not dressed up as a refusal the backend made. The title says where the
/// trouble is; the sentence is the one the failure carried.
void showProblem(BuildContext context, String message) {
  ShadToaster.of(context).show(
    ShadToast.destructive(
      title: const Text('This app could not do that'),
      description: Text(message),
    ),
  );
}

void showDone(BuildContext context, String message) {
  ShadToaster.of(context).show(ShadToast(description: Text(message)));
}

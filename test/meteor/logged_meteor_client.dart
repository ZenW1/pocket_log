import 'package:dart_meteor/dart_meteor.dart';
import 'package:pocket_log/pocket_log.dart';

/// A [MeteorClient] that logs its method calls, subscriptions and connection
/// status to PocketLog's Network page.
class LoggedMeteorClient extends MeteorClient {
  LoggedMeteorClient.connect({required super.url}) : super.connect() {
    status().listen((status) => _network.logEvent(
          source: 'meteor',
          event: status.status.name,
          data: status.reason,
          baseUrl: connection.url,
        ));
  }

  final _network = PocketLog.instance.network;

  @override
  Future<dynamic> call(String name, {List<dynamic> args = const []}) =>
      _track(name, args, () => super.call(name, args: args));

  @override
  Future<dynamic> apply(String name, List<dynamic> args) =>
      _track(name, args, () => super.apply(name, args));

  Future<dynamic> _track(
    String name,
    List<dynamic> args,
    Future<dynamic> Function() send,
  ) async {
    final entry = _network.startSocketRequest(
      event: name,
      namespace: 'method',
      baseUrl: connection.url,
      payload: args,
    );
    try {
      final result = await send();
      entry.complete(result);
      return result;
    } catch (error) {
      entry.fail(_message(error));
      rethrow;
    }
  }

  @override
  SubscriptionHandler subscribe(
    String name, {
    List<dynamic> args = const [],
    Function Function(dynamic error)? onStop,
    Function? onReady,
  }) {
    final entry = _network.startSocketRequest(
      event: name,
      namespace: 'subscription',
      baseUrl: connection.url,
      payload: args,
    );
    return super.subscribe(
      name,
      args: args,
      onReady: () {
        // Sent again after every reconnect; the first one counts.
        if (entry.isPending) entry.complete('ready');
        return onReady?.call();
      },
      onStop: (error) {
        if (error != null) {
          entry.fail(_message(error));
        } else {
          _network.logEvent(
            source: 'meteor',
            event: '$name stopped',
            baseUrl: connection.url,
          );
        }
        onStop?.call(error);
        return () {};
      },
    );
  }

  // Meteor's own one-line message, such as `Not allowed [403]`.
  static Object _message(Object error) => switch (error) {
        MeteorError(message: final String message) => message,
        {'message': final String message} => message,
        _ => error,
      };
}

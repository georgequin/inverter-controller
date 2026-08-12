part of 'settings_cubit.dart';

class SettingsState extends Equatable {
  const SettingsState({
    required this.baseUrl,
    required this.apiKey,
    this.commands = const [],
    this.sending = false,
    this.message,
  });

  final String baseUrl;
  final String apiKey;
  final List<Map<String, dynamic>> commands;
  final bool sending;
  final String? message;

  SettingsState copyWith({
    String? baseUrl,
    String? apiKey,
    List<Map<String, dynamic>>? commands,
    bool? sending,
    String? message,
    bool clearMessage = false,
  }) {
    return SettingsState(
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      commands: commands ?? this.commands,
      sending: sending ?? this.sending,
      message: clearMessage ? null : (message ?? this.message),
    );
  }

  @override
  List<Object?> get props => [baseUrl, apiKey, commands, sending, message];
}

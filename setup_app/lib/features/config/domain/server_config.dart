import '../../../core/constants/app_constants.dart';
import '../../../core/security/cluster_authority.dart';
import '../../../core/security/secret_generator.dart';

enum LlmProviderType {
  deepseek,
  claude,
  offline;

  String get label {
    switch (this) {
      case LlmProviderType.deepseek:
        return 'DeepSeek (deepseek-flash)';
      case LlmProviderType.claude:
        return 'Anthropic (Claude 3.5 Sonnet)';
      case LlmProviderType.offline:
        return 'Offline Synthesizer (Zero-Network Deterministic)';
    }
  }

  String get defaultModel {
    switch (this) {
      case LlmProviderType.deepseek:
        return AppConstants.defaultDeepSeekModel;
      case LlmProviderType.claude:
        return AppConstants.defaultClaudeModel;
      case LlmProviderType.offline:
        return 'offline-synthesizer';
    }
  }

  String get apiKeyHint {
    switch (this) {
      case LlmProviderType.deepseek:
        return 'sk-...';
      case LlmProviderType.claude:
        return 'sk-ant-... (Optional)';
      case LlmProviderType.offline:
        return 'No key required (Deterministic offline)';
    }
  }
}

class ServerConfig {
  final String serverName;
  final int serverPort;
  final String repoUrl;
  final LlmProviderType llmProvider;
  final String llmApiKey;
  final String claudeApiKey;
  final String authSecret;
  final String postgresPassword;
  final String postgresUser;
  final String postgresDb;
  final int postgresPort;
  final int redisPort;
  final String? lanIp;

  ServerConfig({
    this.serverName = AppConstants.defaultServerName,
    this.serverPort = AppConstants.defaultPort,
    this.repoUrl = '',
    this.llmProvider = LlmProviderType.deepseek,
    this.llmApiKey = '',
    this.claudeApiKey = '',
    String? authSecret,
    String? postgresPassword,
    this.postgresUser = AppConstants.defaultDbUser,
    this.postgresDb = AppConstants.defaultDbName,
    this.postgresPort = AppConstants.defaultPostgresPort,
    this.redisPort = AppConstants.defaultRedisPort,
    this.lanIp,
  })  : authSecret = authSecret ?? SecretGenerator.generateHexSecret(32),
        postgresPassword = postgresPassword ?? SecretGenerator.generateHexSecret(16);

  String get serverUrl => (lanIp != null && lanIp!.isNotEmpty && lanIp != '127.0.0.1')
      ? 'http://$lanIp:$serverPort'
      : 'http://localhost:$serverPort';

  String get lanUrl => (lanIp != null && lanIp!.isNotEmpty)
      ? 'http://$lanIp:$serverPort'
      : 'http://localhost:$serverPort';

  String get localUrl => 'http://localhost:$serverPort';

  String generateEnvFileContent() {
    final buffer = StringBuffer();
    buffer.writeln('# Unotusk Server Auto-Generated Environment');
    buffer.writeln('APP_NAME="$serverName"');
    buffer.writeln('APP_ENV=production');
    buffer.writeln('DEBUG=false');
    buffer.writeln('PORT=$serverPort');
    buffer.writeln('API_PORT=$serverPort');
    buffer.writeln('POSTGRES_USER=$postgresUser');
    buffer.writeln('POSTGRES_PASSWORD=$postgresPassword');
    buffer.writeln('POSTGRES_DB=$postgresDb');
    buffer.writeln('POSTGRES_PORT=$postgresPort');
    buffer.writeln('REDIS_PORT=$redisPort');
    buffer.writeln('DATABASE_URL=postgresql+asyncpg://$postgresUser:$postgresPassword@postgres:5432/$postgresDb');
    buffer.writeln('SYNC_DATABASE_URL=postgresql://$postgresUser:$postgresPassword@postgres:5432/$postgresDb');
    buffer.writeln('REDIS_URL=redis://redis:6379/0');
    buffer.writeln('AUTH_SECRET=$authSecret');
    buffer.writeln('NEXT_PUBLIC_API_URL=$serverUrl');
    buffer.writeln('CONTROL_PLANE_URL=http://host.docker.internal:28000');
    final dataPlaneSecret = ClusterAuthority.deriveDataPlaneSecret(serverName);
    buffer.writeln('CLUSTER_FEDERATION_SECRET=$dataPlaneSecret');
    if (repoUrl.isNotEmpty) buffer.writeln('TARGET_REPO_URL=$repoUrl');

    // Primary Provider Setting (DeepSeek default / only key)
    if (llmProvider == LlmProviderType.deepseek) {
      buffer.writeln('LLM_PROVIDER=deepseek');
      buffer.writeln('DEEPSEEK_API_KEY=$llmApiKey');
      buffer.writeln('DEEPSEEK_MODEL=${llmProvider.defaultModel}');
    } else if (llmProvider == LlmProviderType.claude) {
      buffer.writeln('LLM_PROVIDER=claude');
      buffer.writeln('ANTHROPIC_API_KEY=$llmApiKey');
      buffer.writeln('ANTHROPIC_MODEL=${llmProvider.defaultModel}');
    } else {
      buffer.writeln('LLM_PROVIDER=offline');
    }

    // Secondary Claude slot (optional, empty for now)
    if (claudeApiKey.isNotEmpty) {
      buffer.writeln('ANTHROPIC_API_KEY=$claudeApiKey');
      buffer.writeln('ANTHROPIC_MODEL=${AppConstants.defaultClaudeModel}');
    } else if (llmProvider != LlmProviderType.claude) {
      buffer.writeln('ANTHROPIC_API_KEY=');
    }

    return buffer.toString();
  }

  ServerConfig copyWith({
    String? serverName,
    int? serverPort,
    String? repoUrl,
    LlmProviderType? llmProvider,
    String? llmApiKey,
    String? claudeApiKey,
    String? authSecret,
    String? postgresPassword,
    String? postgresUser,
    String? postgresDb,
    int? postgresPort,
    int? redisPort,
    String? lanIp,
  }) {
    return ServerConfig(
      serverName: serverName ?? this.serverName,
      serverPort: serverPort ?? this.serverPort,
      repoUrl: repoUrl ?? this.repoUrl,
      llmProvider: llmProvider ?? this.llmProvider,
      llmApiKey: llmApiKey ?? this.llmApiKey,
      claudeApiKey: claudeApiKey ?? this.claudeApiKey,
      authSecret: authSecret ?? this.authSecret,
      postgresPassword: postgresPassword ?? this.postgresPassword,
      postgresUser: postgresUser ?? this.postgresUser,
      postgresDb: postgresDb ?? this.postgresDb,
      postgresPort: postgresPort ?? this.postgresPort,
      redisPort: redisPort ?? this.redisPort,
      lanIp: lanIp ?? this.lanIp,
    );
  }
}

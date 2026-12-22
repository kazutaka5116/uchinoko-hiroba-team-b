package jp.uchinoko.hiroba;

import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.context.annotation.Bean;
import org.testcontainers.containers.PostgreSQLContainer;

/**
 * テスト用の PostgreSQL をコンテナで起動する（Podman か Docker が必要。Podman では DOCKER_HOST を Podman のソケットにする）。
 * <p>
 * コンテナは、設定の違うテスト（KarateApiTest と {@code @DataJpaTest} など）でも 1 つを使い回す。
 * Podman では、同じ JVM から 2 つ目のコンテナを起動しようとすると失敗するため。
 * テストどうしでデータがぶつからないよう、各テストは自分で作ったデータだけを見る。
 */
@TestConfiguration(proxyBeanMethods = false)
public class TestcontainersConfig {

    private static final PostgreSQLContainer<?> POSTGRES = new PostgreSQLContainer<>("postgres:16");

    @Bean
    @ServiceConnection
    PostgreSQLContainer<?> postgres() {
        return POSTGRES;
    }
}

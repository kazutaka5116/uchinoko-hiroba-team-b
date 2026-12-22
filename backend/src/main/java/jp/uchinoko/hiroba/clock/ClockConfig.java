package jp.uchinoko.hiroba.clock;

import java.time.Clock;
import java.time.ZoneId;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.context.annotation.Profile;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.web.SecurityFilterChain;

/**
 * 「今日」と現在時刻を決める {@link Clock}（{@code docs/adr/0001-switchable-clock.md}）。
 * <p>
 * タイムゾーンは日本時間。「今日」は {@code LocalDate.now(clock)} のように、この Clock から取る。
 * {@value #TEST_CLOCK_PROFILE} プロファイルのときだけ、日時を API（{@link TestClockController}）で切り替えられる時計にする。
 * 本番ではこのプロファイルを使わないので、API もそのための認証の設定も作られない。
 */
@Configuration
public class ClockConfig {

    /** 日時を API で切り替えられるようにするプロファイル。E2E（{@code e2e/run.sh}）だけで使う */
    public static final String TEST_CLOCK_PROFILE = "test-clock";

    public static final ZoneId ZONE = ZoneId.of("Asia/Tokyo");

    @Bean
    @Profile("!" + TEST_CLOCK_PROFILE)
    Clock clock() {
        return Clock.system(ZONE);
    }

    @Bean
    @Profile(TEST_CLOCK_PROFILE)
    SwitchableClock switchableClock() {
        return new SwitchableClock(ZONE);
    }

    /**
     * 時計の API はログインせずに呼べるようにする（シナリオの最初、ログインする前に日付を決めるため）。
     * ほかの API の認証の設定（{@code SecurityConfig}）より先に当てはめる。
     */
    @Bean
    @Profile(TEST_CLOCK_PROFILE)
    @Order(Ordered.HIGHEST_PRECEDENCE)
    SecurityFilterChain testClockFilterChain(HttpSecurity http) throws Exception {
        http.securityMatcher("/api/test/clock")
                .csrf(AbstractHttpConfigurer::disable)
                .authorizeHttpRequests(auth -> auth.anyRequest().permitAll());
        return http.build();
    }
}

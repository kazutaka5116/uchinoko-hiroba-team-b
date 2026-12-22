package jp.uchinoko.hiroba;

import java.time.Clock;
import java.time.OffsetDateTime;
import jp.uchinoko.hiroba.clock.ClockConfig;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Primary;

/**
 * Karate では「今日」を起動時に固定する（docs/adr/0001-switchable-clock.md の追記）。
 * シナリオを並列に流すので、途中で時計を切り替えるとほかのシナリオの日付まで変わってしまうため。
 */
@TestConfiguration(proxyBeanMethods = false)
public class FixedClockConfig {

    /** Karate の「今日」。日付の変わり目から離れた正午にする（karate/birthday.feature はこの日付を前提にしている） */
    public static final OffsetDateTime NOW = OffsetDateTime.parse("2027-05-10T12:00:00+09:00");

    @Bean
    @Primary
    Clock fixedClock() {
        return Clock.fixed(NOW.toInstant(), ClockConfig.ZONE);
    }
}

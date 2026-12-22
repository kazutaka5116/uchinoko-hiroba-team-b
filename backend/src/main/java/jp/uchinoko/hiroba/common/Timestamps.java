package jp.uchinoko.hiroba.common;

import java.time.Instant;
import java.time.temporal.ChronoUnit;

public final class Timestamps {

    private Timestamps() {}

    /**
     * 現在時刻を、DB（PostgreSQL の TIMESTAMP WITH TIME ZONE）と同じマイクロ秒の精度で返す。
     * <p>
     * {@code Instant.now()} は Linux ではナノ秒まで持つが、DB にはマイクロ秒までしか入らない。
     * そのまま使うと、保存した直後のレスポンスと、DB から読み直したレスポンスとで値が変わってしまう。
     * Entity の作成日時などには、{@code Instant.now()} ではなくこれを使う。
     */
    public static Instant now() {
        return Instant.now().truncatedTo(ChronoUnit.MICROS);
    }
}

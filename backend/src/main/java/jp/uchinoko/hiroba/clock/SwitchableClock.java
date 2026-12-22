package jp.uchinoko.hiroba.clock;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.util.concurrent.atomic.AtomicReference;

/**
 * テストのときだけ使う、日時を固定できる時計（{@code docs/adr/0001-switchable-clock.md}）。
 * <p>
 * 固定していないときは本当の現在時刻を返す。{@link #fix(Instant)} で固定すると、{@link #reset()} するまでその日時のまま進まない。
 * 1 つのバックエンド全体で共有されるので、E2E ではシナリオの前に毎回 {@link #reset()} する。
 */
public final class SwitchableClock extends Clock {

    private final ZoneId zone;
    /** 固定した日時。null なら固定していない */
    private final AtomicReference<Instant> fixed;

    SwitchableClock(ZoneId zone) {
        this(zone, new AtomicReference<>());
    }

    private SwitchableClock(ZoneId zone, AtomicReference<Instant> fixed) {
        this.zone = zone;
        this.fixed = fixed;
    }

    /** 日時を固定する */
    void fix(Instant instant) {
        fixed.set(instant);
    }

    /** 固定をやめ、本当の現在時刻に戻す */
    void reset() {
        fixed.set(null);
    }

    @Override
    public ZoneId getZone() {
        return zone;
    }

    /** タイムゾーンだけを変えた時計。固定した日時は元の時計と共有する */
    @Override
    public Clock withZone(ZoneId zone) {
        return new SwitchableClock(zone, fixed);
    }

    @Override
    public Instant instant() {
        Instant instant = fixed.get();
        return instant != null ? instant : Instant.now();
    }
}

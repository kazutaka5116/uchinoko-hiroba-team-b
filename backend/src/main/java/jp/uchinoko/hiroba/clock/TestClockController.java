package jp.uchinoko.hiroba.clock;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import java.time.OffsetDateTime;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Profile;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

/** テストのときだけ使える、時計を切り替える API（{@value ClockConfig#TEST_CLOCK_PROFILE} プロファイルのときだけ作られる）。 */
@RestController
@RequestMapping("/api/test/clock")
@Profile(ClockConfig.TEST_CLOCK_PROFILE)
public class TestClockController {

    private static final Logger log = LoggerFactory.getLogger(TestClockController.class);

    /** 固定する日時。時差を付けて渡す（例：2027-05-10T12:00:00+09:00） */
    public record ClockRequest(@NotNull OffsetDateTime now) {}

    private final SwitchableClock clock;

    public TestClockController(SwitchableClock clock) {
        this.clock = clock;
    }

    /** 日時を固定する。元に戻すまで時刻は進まない */
    @PutMapping
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void fix(@Valid @RequestBody ClockRequest request) {
        clock.fix(request.now().toInstant());
        log.info("テスト用の時計を {} に固定しました", request.now().atZoneSameInstant(ClockConfig.ZONE));
    }

    /** 固定をやめ、本当の現在時刻に戻す */
    @DeleteMapping
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void reset() {
        clock.reset();
    }
}

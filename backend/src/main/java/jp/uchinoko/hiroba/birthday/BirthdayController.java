package jp.uchinoko.hiroba.birthday;

import java.util.List;
import jp.uchinoko.hiroba.auth.AuthUser;
import jp.uchinoko.hiroba.birthday.BirthdayDtos.BirthdayResponse;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class BirthdayController {

    private final BirthdayService birthdayService;

    public BirthdayController(BirthdayService birthdayService) {
        this.birthdayService = birthdayService;
    }

    @GetMapping("/api/me/birthdays")
    public List<BirthdayResponse> birthdays(@AuthenticationPrincipal AuthUser me) {
        return birthdayService.todaysBirthdays(me.getId());
    }
}

package jp.uchinoko.hiroba.birthday;

import java.time.Clock;
import java.time.LocalDate;
import java.util.List;
import jp.uchinoko.hiroba.birthday.BirthdayDtos.BirthdayResponse;
import jp.uchinoko.hiroba.pet.PetRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** お誕生日のお知らせ（docs/stories/birthday-notification.md）。「今日」は {@link Clock} から取る（docs/adr/0001-switchable-clock.md） */
@Service
@Transactional(readOnly = true)
public class BirthdayService {

    private final PetRepository pets;
    private final Clock clock;

    public BirthdayService(PetRepository pets, Clock clock) {
        this.pets = pets;
        this.clock = clock;
    }

    /** 今日（日本時間。{@link Clock} のタイムゾーンで決まる）が誕生日の、フォロー中の子。誕生日が非公開の子は出さない */
    public List<BirthdayResponse> todaysBirthdays(Long viewerId) {
        LocalDate today = LocalDate.now(clock);
        return pets.findFollowedWithPublicBirthdayOn(viewerId, today.getMonthValue(), today.getDayOfMonth()).stream()
                .map(BirthdayResponse::from)
                .toList();
    }
}

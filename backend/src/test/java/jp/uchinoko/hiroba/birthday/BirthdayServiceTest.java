package jp.uchinoko.hiroba.birthday;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.Clock;
import java.time.Instant;
import java.util.List;
import jp.uchinoko.hiroba.birthday.BirthdayDtos.BirthdayResponse;
import jp.uchinoko.hiroba.clock.ClockConfig;
import jp.uchinoko.hiroba.pet.Pet;
import jp.uchinoko.hiroba.pet.PetRepository;
import org.junit.jupiter.api.Test;

/** 「今日」を日本時間で決めて、その月日のお知らせを取り出すか（DB はモック。クエリは PetRepositoryBirthdayTest で確かめる）。 */
class BirthdayServiceTest {

    private static final long VIEWER_ID = 1L;

    private final PetRepository pets = mock(PetRepository.class);

    private BirthdayService serviceAt(String instant) {
        return new BirthdayService(pets, Clock.fixed(Instant.parse(instant), ClockConfig.ZONE));
    }

    @Test
    void 日本時間で日付が変わっていれば_UTCではまだ前日でも_日本時間の今日の月日で探す() {
        // 2027-05-10 00:30（日本時間）
        serviceAt("2027-05-09T15:30:00Z").todaysBirthdays(VIEWER_ID);
        verify(pets).findFollowedWithPublicBirthdayOn(VIEWER_ID, 5, 10);
    }

    @Test
    void 日本時間でまだ日付が変わっていなければ_今日の月日で探す() {
        // 2027-05-10 23:59（日本時間）
        serviceAt("2027-05-10T14:59:00Z").todaysBirthdays(VIEWER_ID);
        verify(pets).findFollowedWithPublicBirthdayOn(VIEWER_ID, 5, 10);
    }

    @Test
    void 日本時間で翌日になっていれば_UTCではまだ同じ日でも_翌日の月日で探す() {
        // 2027-05-11 00:30（日本時間）
        serviceAt("2027-05-10T15:30:00Z").todaysBirthdays(VIEWER_ID);
        verify(pets).findFollowedWithPublicBirthdayOn(VIEWER_ID, 5, 11);
    }

    @Test
    void 見つかったペットのIDと名前とアバターを返す() {
        Pet pochi = mock(Pet.class);
        when(pochi.getId()).thenReturn(7L);
        when(pochi.getName()).thenReturn("ポチ");
        when(pochi.getAvatarKey()).thenReturn("seed-pochi.svg");
        when(pets.findFollowedWithPublicBirthdayOn(VIEWER_ID, 5, 10)).thenReturn(List.of(pochi));

        List<BirthdayResponse> result = serviceAt("2027-05-10T03:00:00Z").todaysBirthdays(VIEWER_ID);

        assertThat(result).containsExactly(new BirthdayResponse(7L, "ポチ", "/api/images/seed-pochi.svg"));
    }
}

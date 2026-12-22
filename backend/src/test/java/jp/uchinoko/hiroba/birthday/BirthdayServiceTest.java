package jp.uchinoko.hiroba.birthday;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.Clock;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import jp.uchinoko.hiroba.birthday.BirthdayDtos.BirthdayResponse;
import jp.uchinoko.hiroba.clock.ClockConfig;
import jp.uchinoko.hiroba.pet.Pet;
import jp.uchinoko.hiroba.pet.PetRepository;
import jp.uchinoko.hiroba.post.PostRepository;
import org.junit.jupiter.api.Test;

/**
 * 「今日」を日本時間で決めて、その月日のお知らせを取り出すか。お祝いコメントの移り先を正しく決めるか。
 * DB はモック。クエリは PetRepositoryBirthdayTest・PostRepositoryLatestTest で確かめる。
 */
class BirthdayServiceTest {

    private static final long VIEWER_ID = 1L;

    private static final String TODAY_NOON = "2027-05-10T03:00:00Z";

    private final PetRepository pets = mock(PetRepository.class);
    private final PostRepository posts = mock(PostRepository.class);

    private BirthdayService serviceAt(String instant) {
        return new BirthdayService(pets, posts, Clock.fixed(Instant.parse(instant), ClockConfig.ZONE));
    }

    private Pet pet(long id, String name, boolean memorial) {
        Pet pet = mock(Pet.class);
        when(pet.getId()).thenReturn(id);
        when(pet.getName()).thenReturn(name);
        when(pet.isMemorial()).thenReturn(memorial);
        return pet;
    }

    private void todaysPets(Pet... found) {
        when(pets.findFollowedWithPublicBirthdayOn(VIEWER_ID, 5, 10)).thenReturn(List.of(found));
    }

    /** ペットごとの最新の投稿（{@code [ペットの ID, 投稿の ID]} の行） */
    private void latestPosts(Object[]... rows) {
        when(posts.findLatestPostIdByPetIds(any())).thenReturn(List.of(rows));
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

        assertThat(result).containsExactly(new BirthdayResponse(7L, "ポチ", "/api/images/seed-pochi.svg", null));
    }

    @Test
    void 投稿がある子は_最新の投稿へ移る() {
        todaysPets(pet(7L, "ポチ", false), pet(8L, "ミケ", false));
        latestPosts(new Object[] {7L, 70L}, new Object[] {8L, 80L});

        List<BirthdayResponse> result = serviceAt(TODAY_NOON).todaysBirthdays(VIEWER_ID);

        assertThat(result).extracting(BirthdayResponse::celebratePostId).containsExactly(70L, 80L);
    }

    @Test
    void 投稿が1件もない子は_移り先がない() {
        todaysPets(pet(7L, "ポチ", false));
        latestPosts();

        List<BirthdayResponse> result = serviceAt(TODAY_NOON).todaysBirthdays(VIEWER_ID);

        assertThat(result).extracting(BirthdayResponse::celebratePostId).containsOnlyNulls();
    }

    @Test
    void メモリアルの子は_投稿があっても移り先がなく_最新の投稿も探さない() {
        todaysPets(pet(7L, "ポチ", true), pet(8L, "ミケ", false));
        // 本物のクエリと同じく、渡したペットの行だけを返す。メモリアルの子（7）も渡すと、ミケの行も返らない
        List<Object[]> mikeOnly = List.<Object[]>of(new Object[] {8L, 80L});
        when(posts.findLatestPostIdByPetIds(List.of(8L))).thenReturn(mikeOnly);

        List<BirthdayResponse> result = serviceAt(TODAY_NOON).todaysBirthdays(VIEWER_ID);

        assertThat(result).extracting(BirthdayResponse::celebratePostId).containsExactly(null, 80L);
    }

    @Test
    void ボタンを出す子がいなければ_投稿を探さない() {
        // 空の in () は SQL の誤りになるので、クエリを呼ばない
        todaysPets(pet(7L, "ポチ", true));

        serviceAt(TODAY_NOON).todaysBirthdays(VIEWER_ID);

        verify(posts, never()).findLatestPostIdByPetIds(any(Collection.class));
    }
}

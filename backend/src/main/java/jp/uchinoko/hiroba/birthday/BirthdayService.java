package jp.uchinoko.hiroba.birthday;

import java.time.Clock;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import jp.uchinoko.hiroba.birthday.BirthdayDtos.BirthdayResponse;
import jp.uchinoko.hiroba.common.Counts;
import jp.uchinoko.hiroba.pet.Pet;
import jp.uchinoko.hiroba.pet.PetRepository;
import jp.uchinoko.hiroba.post.PostRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** お誕生日のお知らせ（docs/stories/birthday-notification.md）。「今日」は {@link Clock} から取る（docs/adr/0001-switchable-clock.md） */
@Service
@Transactional(readOnly = true)
public class BirthdayService {

    private final PetRepository pets;
    private final PostRepository posts;
    private final Clock clock;

    public BirthdayService(PetRepository pets, PostRepository posts, Clock clock) {
        this.pets = pets;
        this.posts = posts;
        this.clock = clock;
    }

    /**
     * 今日（日本時間。{@link Clock} のタイムゾーンで決まる）が誕生日の、フォロー中の子。誕生日が非公開の子は出さない。
     * お祝いコメントの移り先は、その子の最新の投稿。投稿が 1 件もない子とメモリアルの子は移り先なし（null）。
     */
    public List<BirthdayResponse> todaysBirthdays(Long viewerId) {
        LocalDate today = LocalDate.now(clock);
        List<Pet> found = pets.findFollowedWithPublicBirthdayOn(viewerId, today.getMonthValue(), today.getDayOfMonth());
        Map<Long, Long> celebratePostIds = latestPostIds(
                found.stream().filter(pet -> !pet.isMemorial()).map(Pet::getId).toList());
        return found.stream()
                .map(pet -> BirthdayResponse.from(pet, celebratePostIds.get(pet.getId())))
                .toList();
    }

    /** ペットごとの最新の投稿の ID を、1 回のクエリでまとめて取る（N+1 を避ける）。空の {@code in ()} は SQL の誤りになるので呼ばない */
    private Map<Long, Long> latestPostIds(List<Long> petIds) {
        if (petIds.isEmpty()) {
            return Map.of();
        }
        return Counts.toMap(posts.findLatestPostIdByPetIds(petIds));
    }
}

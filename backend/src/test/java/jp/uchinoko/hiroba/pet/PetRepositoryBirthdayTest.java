package jp.uchinoko.hiroba.pet;

import static org.assertj.core.api.Assertions.assertThat;

import jp.uchinoko.hiroba.TestcontainersConfig;
import jp.uchinoko.hiroba.follow.Follow;
import jp.uchinoko.hiroba.user.User;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.jdbc.AutoConfigureTestDatabase;
import org.springframework.boot.test.autoconfigure.orm.jpa.DataJpaTest;
import org.springframework.boot.test.autoconfigure.orm.jpa.TestEntityManager;
import org.springframework.context.annotation.Import;

/** 今日が誕生日のフォロー中のペットを取り出すクエリ（本物の PostgreSQL で確かめる）。 */
@DataJpaTest
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
@Import(TestcontainersConfig.class)
class PetRepositoryBirthdayTest {

    @Autowired
    TestEntityManager em;

    @Autowired
    PetRepository pets;

    private User owner;
    private User fan;

    @BeforeEach
    void setUp() {
        owner = em.persist(new User("owner@example.com", "x", "はな"));
        fan = em.persist(new User("fan@example.com", "x", "たろう"));
    }

    private Pet pet(String name, Integer month, Integer day, boolean birthdayPublic) {
        Pet pet = new Pet(owner, name, Species.DOG);
        pet.setBirthday(month == null ? null : 2019, month, day);
        pet.setBirthdayPublic(birthdayPublic);
        return em.persist(pet);
    }

    private void follow(Pet pet) {
        em.persist(new Follow(fan, pet));
    }

    @Test
    void フォローしていて_誕生日が公開で_月日が同じペットを返す() {
        Pet today = pet("今日の子", 5, 10, true);
        follow(today);

        assertThat(pets.findFollowedWithPublicBirthdayOn(fan.getId(), 5, 10)).containsExactly(today);
    }

    @Test
    void 誕生年が違っても_月日が同じなら返す() {
        Pet older = pet("年上の子", 5, 10, true);
        older.setBirthday(2010, 5, 10);
        follow(older);

        assertThat(pets.findFollowedWithPublicBirthdayOn(fan.getId(), 5, 10)).containsExactly(older);
    }

    @Test
    void 月日が違うペットは返さない() {
        follow(pet("明日の子", 5, 11, true));
        follow(pet("昨日の子", 5, 9, true));
        follow(pet("別の月の子", 6, 10, true));

        assertThat(pets.findFollowedWithPublicBirthdayOn(fan.getId(), 5, 10)).isEmpty();
    }

    @Test
    void 誕生日が非公開のペットは_フォローしていても返さない() {
        follow(pet("非公開の子", 5, 10, false));

        assertThat(pets.findFollowedWithPublicBirthdayOn(fan.getId(), 5, 10)).isEmpty();
    }

    @Test
    void フォローしていないペットは返さない() {
        pet("フォローしていない子", 5, 10, true);

        assertThat(pets.findFollowedWithPublicBirthdayOn(fan.getId(), 5, 10)).isEmpty();
    }

    @Test
    void ほかの人がフォローしているだけのペットは返さない() {
        User other = em.persist(new User("other@example.com", "x", "ゆき"));
        em.persist(new Follow(other, pet("ほかの人の子", 5, 10, true)));

        assertThat(pets.findFollowedWithPublicBirthdayOn(fan.getId(), 5, 10)).isEmpty();
    }

    @Test
    void 誕生日が未登録のペットは返さない() {
        follow(pet("未登録の子", null, null, true));

        assertThat(pets.findFollowedWithPublicBirthdayOn(fan.getId(), 5, 10)).isEmpty();
    }
}

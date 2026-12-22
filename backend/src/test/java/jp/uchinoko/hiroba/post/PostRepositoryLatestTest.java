package jp.uchinoko.hiroba.post;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import jp.uchinoko.hiroba.TestcontainersConfig;
import jp.uchinoko.hiroba.common.Counts;
import jp.uchinoko.hiroba.pet.Pet;
import jp.uchinoko.hiroba.pet.Species;
import jp.uchinoko.hiroba.user.User;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.jdbc.AutoConfigureTestDatabase;
import org.springframework.boot.test.autoconfigure.orm.jpa.DataJpaTest;
import org.springframework.boot.test.autoconfigure.orm.jpa.TestEntityManager;
import org.springframework.context.annotation.Import;

/** ペットごとの最新の投稿の ID を、まとめて取り出すクエリ（本物の PostgreSQL で確かめる）。 */
@DataJpaTest
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
@Import(TestcontainersConfig.class)
class PostRepositoryLatestTest {

    @Autowired
    TestEntityManager em;

    @Autowired
    PostRepository posts;

    private User owner;

    @BeforeEach
    void setUp() {
        owner = em.persist(new User("owner@example.com", "x", "はな"));
    }

    private Pet pet(String name) {
        return em.persist(new Pet(owner, name, Species.DOG));
    }

    private Post post(Pet pet, String createdAt) {
        Post post = new Post(pet, null, "seed-post.svg");
        post.setCreatedAt(Instant.parse(createdAt));
        return em.persist(post);
    }

    private Map<Long, Long> latest(Pet... pets) {
        em.flush();
        List<Long> ids = List.of(pets).stream().map(Pet::getId).toList();
        return Counts.toMap(posts.findLatestPostIdByPetIds(ids));
    }

    @Test
    void 作成日時がいちばん新しい投稿のIDを返す() {
        Pet pochi = pet("ポチ");
        Post latest = post(pochi, "2027-05-09T09:00:00Z");
        // 作成日時の順と ID の順を逆にして、ID ではなく作成日時で選んでいることを確かめる
        post(pochi, "2027-05-08T09:00:00Z");

        assertThat(latest(pochi)).containsExactlyEntriesOf(Map.of(pochi.getId(), latest.getId()));
    }

    @Test
    void 作成日時が同じなら_IDの大きいほうを返す() {
        Pet pochi = pet("ポチ");
        post(pochi, "2027-05-09T09:00:00Z");
        Post later = post(pochi, "2027-05-09T09:00:00Z");

        assertThat(latest(pochi)).containsExactlyEntriesOf(Map.of(pochi.getId(), later.getId()));
    }

    @Test
    void 複数のペットの最新の投稿を_ペットごとに返す() {
        Pet pochi = pet("ポチ");
        Pet mike = pet("ミケ");
        post(pochi, "2027-05-01T09:00:00Z");
        Post pochiLatest = post(pochi, "2027-05-02T09:00:00Z");
        Post mikeLatest = post(mike, "2027-04-01T09:00:00Z");

        assertThat(latest(pochi, mike))
                .containsExactlyInAnyOrderEntriesOf(
                        Map.of(pochi.getId(), pochiLatest.getId(), mike.getId(), mikeLatest.getId()));
    }

    @Test
    void 投稿が1件もないペットは_結果に含まない() {
        Pet pochi = pet("ポチ");
        Pet noPosts = pet("投稿なし");
        Post latest = post(pochi, "2027-05-09T09:00:00Z");

        assertThat(latest(pochi, noPosts)).containsExactlyEntriesOf(Map.of(pochi.getId(), latest.getId()));
    }

    @Test
    void 指定していないペットの投稿は_結果に含まない() {
        Pet pochi = pet("ポチ");
        Pet other = pet("ほかの子");
        Post latest = post(pochi, "2027-05-09T09:00:00Z");
        post(other, "2027-05-10T09:00:00Z");

        assertThat(latest(pochi)).containsExactlyEntriesOf(Map.of(pochi.getId(), latest.getId()));
    }
}

package jp.uchinoko.hiroba.post;

import java.util.Collection;
import java.util.List;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface PostRepository extends JpaRepository<Post, Long> {

    @EntityGraph(attributePaths = "pet")
    List<Post> findByPetIdInOrderByCreatedAtDescIdDesc(Collection<Long> petIds, Pageable pageable);

    @EntityGraph(attributePaths = "pet")
    List<Post> findByPetIdOrderByCreatedAtDescIdDesc(Long petId, Pageable pageable);

    @Query("select p.pet.id, count(p) from Post p where p.pet.id in :petIds group by p.pet.id")
    List<Object[]> countByPetIds(@Param("petIds") Collection<Long> petIds);

    /**
     * ペットごとの、いちばん新しい投稿の ID。{@code [ペットの ID, 投稿の ID]} の行で返す（{@code Counts.toMap} で Map にできる）。
     * 投稿が 1 件もないペットの行はない。作成日時が同じなら ID の大きいほう（タイムラインと同じ並び）。
     */
    @Query(value = """
                    select distinct on (pet_id) pet_id, id from posts
                    where pet_id in (:petIds)
                    order by pet_id, created_at desc, id desc
                    """, nativeQuery = true)
    List<Object[]> findLatestPostIdByPetIds(@Param("petIds") Collection<Long> petIds);
}

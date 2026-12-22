package jp.uchinoko.hiroba.pet;

import java.util.List;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface PetRepository extends JpaRepository<Pet, Long> {

    @EntityGraph(attributePaths = "owner")
    List<Pet> findByOwnerIdOrderByCreatedAtAsc(Long ownerId);

    @EntityGraph(attributePaths = "owner")
    List<Pet> findByNameContainingIgnoreCaseOrderByCreatedAtDesc(String name);

    /** ユーザーがフォローしているペットのうち、誕生日が公開で、誕生日の月日が指定の月日と同じもの */
    @Query("""
            select p from Follow f join f.pet p
            where f.follower.id = :userId
              and p.birthdayPublic = true
              and p.birthMonth = :month
              and p.birthDay = :day
            order by p.id
            """)
    List<Pet> findFollowedWithPublicBirthdayOn(
            @Param("userId") Long userId, @Param("month") int month, @Param("day") int day);
}

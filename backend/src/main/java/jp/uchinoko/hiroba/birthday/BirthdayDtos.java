package jp.uchinoko.hiroba.birthday;

import jp.uchinoko.hiroba.image.ImageStorage;
import jp.uchinoko.hiroba.pet.Pet;

public final class BirthdayDtos {

    private BirthdayDtos() {}

    /**
     * お誕生日のお知らせ 1 件。いまは「今日が誕生日の、フォロー中の子」だけ（スライス 1・2）。
     *
     * @param celebratePostId 「お祝いコメントを書く」ボタンの移り先の投稿。ボタンを出さない子は null
     */
    public record BirthdayResponse(Long petId, String name, String avatarUrl, Long celebratePostId) {

        public static BirthdayResponse from(Pet pet, Long celebratePostId) {
            return new BirthdayResponse(
                    pet.getId(), pet.getName(), ImageStorage.url(pet.getAvatarKey()), celebratePostId);
        }
    }
}

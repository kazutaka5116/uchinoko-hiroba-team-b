package jp.uchinoko.hiroba.birthday;

import jp.uchinoko.hiroba.image.ImageStorage;
import jp.uchinoko.hiroba.pet.Pet;

public final class BirthdayDtos {

    private BirthdayDtos() {}

    /** お誕生日のお知らせ 1 件。いまは「今日が誕生日の、フォロー中の子」だけ（スライス 1） */
    public record BirthdayResponse(Long petId, String name, String avatarUrl) {

        public static BirthdayResponse from(Pet pet) {
            return new BirthdayResponse(pet.getId(), pet.getName(), ImageStorage.url(pet.getAvatarKey()));
        }
    }
}

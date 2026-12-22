// レスポンスの形（Karate の match で使う）。docs/openapi.yaml の components.schemas に対応する。
// 使い方：Background で * def schema = call read('classpath:karate/common/schemas.js')
function fn() {
  var dateTime = '#regex \\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(\\.\\d+)?Z';
  var species = '#regex (DOG|CAT|OTHER)';
  var user = { id: '#number', displayName: '#string' };
  var petSummary = { id: '#number', name: '#string', species: species, avatarUrl: '##string', memorial: '#boolean' };
  return {
    me: { id: '#number', email: '#string', displayName: '#string' },
    user: user,
    pet: {
      id: '#number', name: '#string', species: species, bio: '##string', avatarUrl: '##string',
      owner: user, birthday: '##object', birthdayPublic: '#boolean', memorial: '#boolean',
      followerCount: '#number', postCount: '#number', followedByMe: '#boolean', mine: '#boolean'
    },
    petSummary: petSummary,
    post: {
      id: '#number', pet: petSummary, caption: '##string', imageUrl: '#regex /api/images/.+', createdAt: dateTime,
      likeCount: '#number', likedByMe: '#boolean', commentCount: '#number', mine: '#boolean'
    },
    birthdayNotice: { petId: '#number', name: '#string', avatarUrl: '##string', celebratePostId: '##number' },
    comment: { id: '#number', user: user, body: '#string', createdAt: dateTime, mine: '#boolean' },
    // アップロードした PNG の URL（キーは UUID ＋拡張子）
    uploadedPngUrl: '#regex /api/images/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\\.png',
    // アプリのエラー（ApiExceptionHandler）
    appError: function (message, errors) {
      return { message: message, errors: errors || {} };
    },
    // Spring Boot 標準のエラー（アプリが個別に扱っていないもの）。message はない
    springError: function (status, error, path) {
      return { timestamp: '#string', status: status, error: error, path: path };
    }
  };
}

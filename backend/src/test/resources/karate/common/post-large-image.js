// 5MB をこえる画像を multipart で送り、{ status, response } を返す。
//
// Karate の HTTP クライアント（Apache HttpClient）では、サーバーが本文を読み切る前に 413 を返して接続を閉じると、
// 送信中に Broken pipe になり、レスポンスを読めない。JDK の HttpClient はこの場合もレスポンスを受け取れるので、こちらで送る。
//
// 使い方：
//   * def postLargeImage = read('classpath:karate/common/post-large-image.js')
//   * def result = postLargeImage({ path: '/api/posts', sessionId: owner.sessionId, fields: { petId: petId } })
// 引数: path、sessionId、fields（省略可。ファイル以外の項目）、size（省略可。既定は 5MB＋10万バイト）
function fn(args) {
  var HttpClient = Java.type('java.net.http.HttpClient');
  var Version = Java.type('java.net.http.HttpClient$Version');
  var HttpRequest = Java.type('java.net.http.HttpRequest');
  var BodyPublishers = Java.type('java.net.http.HttpRequest$BodyPublishers');
  var BodyHandlers = Java.type('java.net.http.HttpResponse$BodyHandlers');
  var URI = Java.type('java.net.URI');
  var ByteArray = Java.type('byte[]');
  var String = Java.type('java.lang.String');

  var size = args.size || (5 * 1024 * 1024 + 100000);
  var boundary = 'karate-' + java.util.UUID.randomUUID();
  var out = new java.io.ByteArrayOutputStream();
  var write = function (text) { out.writeBytes(new String(text).getBytes('UTF-8')); };
  var fields = args.fields || {};
  for (var name in fields) {
    write('--' + boundary + '\r\nContent-Disposition: form-data; name="' + name + '"\r\n\r\n' + fields[name] + '\r\n');
  }
  write('--' + boundary + '\r\nContent-Disposition: form-data; name="image"; filename="big.png"\r\nContent-Type: image/png\r\n\r\n');
  out.writeBytes(new ByteArray(size));
  write('\r\n--' + boundary + '--\r\n');

  var request = HttpRequest.newBuilder(URI.create(karate.get('baseUrl') + args.path))
      .header('Content-Type', 'multipart/form-data; boundary=' + boundary)
      .header('Cookie', 'JSESSIONID=' + args.sessionId)
      .header('Accept-Language', 'ja')
      .POST(BodyPublishers.ofByteArray(out.toByteArray()))
      .build();
  var client = HttpClient.newBuilder().version(Version.HTTP_1_1).build();
  var res = client.send(request, BodyHandlers.ofString());
  var body = res.body();
  return { status: res.statusCode(), response: body ? JSON.parse(body) : body };
}

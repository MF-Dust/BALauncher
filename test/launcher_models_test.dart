import 'package:balauncher/src/models/launcher_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('launcher content parser reads banner loop and news data', () {
    final content = parseLauncherContent({
      'operations_resource_open': true,
      'banner_loop': true,
      'time_interval': 7,
      'operations_banner_list': [
        {
          'banner_title': 'Event',
          'banner_img': 'https://example.test/banner.png',
          'jump_url': 'https://example.test/event',
        },
      ],
      'news_list': {
        'data': {
          'news': [
            {
              'typeLabel': 'News',
              'rows': [
                {
                  'title': 'Maintenance',
                  'publishTime': '2026-04-26T00:00:00Z',
                  'link': 'https://example.test/news',
                },
              ],
            },
          ],
        },
      },
    });

    expect(content.bannerLoop, isTrue);
    expect(content.bannerInterval, const Duration(seconds: 7));
    expect(content.banners.single.title, 'Event');
    expect(content.banners.single.linkUrl, 'https://example.test/event');
    expect(content.newsCategories, hasLength(2));
    expect(content.newsCategories.last.label, 'News');
    expect(content.newsCategories.last.items.single.date, '2026/04/26');
  });

  test(
    'launcher content parser hides banners when operations are disabled',
    () {
      final content = parseLauncherContent({
        'operations_resource_open': false,
        'operations_banner_list': [
          {'banner_img': 'https://example.test/banner.png'},
        ],
      });

      expect(content.banners, isEmpty);
    },
  );

  test('client info parser reads notice and about links', () {
    final info = ClientInfo.fromJson({
      'launcher_background_img': 'https://example.test/bg.png',
      'launcher_background_img_crc64': '123',
      'notice_pop_open': true,
      'notice_content': 'Read this first.',
      'exit_launcher_open': true,
      'config_open': true,
      'copyright_information': 'Copyright',
      'privacy_policy': 'https://example.test/privacy',
      'user_agreement': 'https://example.test/agreement',
    });

    expect(info.backgroundImageUrl, 'https://example.test/bg.png');
    expect(info.notice.shouldShow, isTrue);
    expect(info.notice.exitLauncherOpen, isTrue);
    expect(info.configOpen, isTrue);
    expect(info.privacyPolicy, 'https://example.test/privacy');
    expect(info.userAgreement, 'https://example.test/agreement');
  });

  test('media parser reads social QR codes and support contact', () {
    final media = parseMediaInfo({
      'social_media_resource_open': true,
      'social_media_resource_list': [
        {
          'social_media_channel': 'X',
          'jump_url': 'https://example.test/x',
          'qr_img': 'https://example.test/qr.png',
        },
      ],
      'contact_customer_complaint': true,
      'contact_customer_complaint_type': 2,
      'mail_customer_complaint_url': 'support@example.test',
    });

    expect(media.links.single.channel, 'X');
    expect(media.links.single.qrUrl, 'https://example.test/qr.png');
    expect(media.support.enabled, isTrue);
    expect(media.support.launchUrl, 'mailto:support@example.test');
  });

  test('media parser keeps support contact when social links are disabled', () {
    final media = parseMediaInfo({
      'social_media_resource_open': false,
      'contact_customer_complaint': true,
      'contact_customer_complaint_type': 0,
      'web_customer_complaint_url': 'https://example.test/support',
    });

    expect(media.links, isEmpty);
    expect(media.support.launchUrl, 'https://example.test/support');
  });
}

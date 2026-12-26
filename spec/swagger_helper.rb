# frozen_string_literal: true

require 'rails_helper'

reader_settings = {
  font: { '$ref' => '#/components/schemas/ReaderFont' },
  font_size: { type: :integer, minimum: User::READER_FONT_SIZES.min, maximum: User::READER_FONT_SIZES.max, description: 'Percent of the default size' },
  theme: { '$ref' => '#/components/schemas/ReaderTheme' },
  margins: { '$ref' => '#/components/schemas/ReaderMargins' }
}

comic_settings = {
  direction: { '$ref' => '#/components/schemas/ComicDirection' },
  layout: { '$ref' => '#/components/schemas/ComicLayout' },
  standalone_pages: { type: :array, maxItems: ComicSetting::MAX_STANDALONE_PAGES, items: { type: :integer, minimum: 1 },
                      description: 'Pages (Locator `position`) shown alone in the `double` layout, besides the first page and the wide ones. The pages after one pair up again, which fixes a badly cut scan.' }
}

job = {
  id: { type: :integer, format: :int64 }, kind: { type: :string, description: 'Stable name, such as `library_scan_job`. New kinds may appear.' },
  label: { type: :string, description: 'What the job does, in the language of the account' },
  book_id: { type: :integer, format: :int64, nullable: true }, library_id: { type: :integer, format: :int64, nullable: true, description: 'Only for a job about a whole library' },
  subject_name: { type: :string, nullable: true, description: 'Title of the book or name of the library' }
}
ids = { type: :array, items: { type: :integer, format: :int64 } }
epub_issues = { type: :array, items: { '$ref' => '#/components/schemas/EpubIssue' } }
book_file = {
  book: { '$ref' => '#/components/schemas/Book' }, relative_path: { type: :string, description: 'Path of the file in its library' },
  writable: { type: :boolean, description: 'False in a read-only library, whose files are never changed, moved or removed' }
}
list_of = lambda do |schema|
  { type: :object, required: %w[ data meta ],
    properties: { data: { type: :array, items: { '$ref' => "#/components/schemas/#{schema}" } }, meta: { '$ref' => '#/components/schemas/PageMeta' } } }
end
book_filter = {
  library_ids: { type: :array, items: { type: :integer, format: :int64 } },
  author_id: { type: :integer, format: :int64, nullable: true },
  series_id: { type: :integer, format: :int64, nullable: true },
  tag_id: { type: :integer, format: :int64, nullable: true },
  language: { type: :string, maxLength: 20, nullable: true },
  formats: { type: :array, items: { '$ref' => '#/components/schemas/BookFormat' } },
  length: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/BookLength' } ] },
  status: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/ReadStatusFilter' } ] },
  has_cover: { type: :boolean, nullable: true },
  added_since: { type: :string, format: :date, nullable: true },
  added_until: { type: :string, format: :date, nullable: true },
  published_from: { type: :integer, minimum: 1, maximum: 9999, nullable: true },
  published_to: { type: :integer, minimum: 1, maximum: 9999, nullable: true },
  sort: { '$ref' => '#/components/schemas/BookSort' },
  direction: { '$ref' => '#/components/schemas/SortDirection' }
}
year_book = {
  id: { type: :integer, format: :int64 }, title: { type: :string, description: 'The file name when the book has no title' },
  authors: { type: :array, items: { '$ref' => '#/components/schemas/BookAuthor' } },
  cover: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/BookCover' } ] }
}
nullable = ->(schema) { schema.key?('$ref') ? { nullable: true, allOf: [ schema ] } : schema.merge(nullable: true) }

RSpec.configure do |config|
  # Specify a root folder where Swagger JSON files are generated
  # NOTE: If you're using the rswag-api to serve API descriptions, you'll need
  # to ensure that it's configured to serve Swagger from the same folder
  config.openapi_root = Rails.root.join('swagger').to_s

  # Define one or more Swagger documents and provide global metadata for each one
  # When you run the 'rswag:specs:swaggerize' rake task, the complete Swagger will
  # be generated at the provided relative path under openapi_root
  # By default, the operations defined in spec files are added to the first
  # document below. You can override this behavior by adding a openapi_spec tag to the
  # the root example_group in your specs, e.g. describe '...', openapi_spec: 'v2/swagger.json'
  config.openapi_specs = {
    'v1/swagger.yaml' => {
      openapi: '3.0.1',
      info: {
        title: 'SnugRead API',
        version: 'v1'
      },
      paths: {},
      components: {
        schemas: {
          ApiError: {
            type: :object, required: %w[ error ],
            properties: { error: { '$ref' => '#/components/schemas/ApiErrorDetail' } }
          },
          ApiErrorDetail: {
            type: :object, required: %w[ code message ],
            properties: {
              code: { type: :string, example: 'not_found' }, message: { type: :string, example: 'Book not found', description: 'For people, in the language of the user of the token, otherwise of the `Accept-Language` header' },
              details: { type: :object, additionalProperties: { type: :array, items: { type: :string } }, description: 'Validation messages by attribute (422 only)' }
            }
          },
          PageMeta: {
            type: :object, required: %w[ next_cursor per_page ],
            properties: { next_cursor: { type: :string, nullable: true, description: 'Null on the last page' }, per_page: { type: :integer } }
          },
          SyncMeta: {
            type: :object, required: %w[ next_cursor per_page server_time ],
            properties: { next_cursor: { type: :string, nullable: true, description: 'Null on the last page' }, per_page: { type: :integer },
                          server_time: { type: :string, format: 'date-time', description: 'The next `updated_since`. A few seconds in the past, so that no change is missed: ' \
                                                                                          'the latest records can be listed again, unchanged.' } }
          },
          ServerInfo: {
            type: :object, required: %w[ identifier can_send_email max_upload_size upload_formats finished_percentage ],
            properties: {
              identifier: {
                type: :string, format: :uuid,
                description: 'Random, created once and kept across restarts, updates and changes of address: two addresses with the same identifier normally lead to the same server. ' \
                             'It is public and not a proof of identity: any server can send the same value, and a copy restored from a backup does. Never send a token or a password to an address because of it alone.'
              },
              can_send_email: { type: :boolean, description: 'Whether magic links and invitations can be emailed' },
              max_upload_size: { type: :integer, format: :int64, description: 'Largest book file accepted, in bytes' },
              upload_formats: { type: :array, items: { '$ref' => '#/components/schemas/BookFormat' }, description: 'Detected from the content of the file' },
              finished_percentage: { type: :number, format: :double, minimum: 0, maximum: 1, description: 'Progress `percentage` from which the server marks a book as `read`' },
              features: {
                type: :array, items: { type: :string }, example: %w[ book_text_search book_changes ],
                description: 'What this version of the server has among the additions to version 1 of the API; missing on a server older than this list. New names may appear, ignore the unknown ones. ' \
                             '`book_text_search`: `searchBooks`. `book_changes`: `listBookChanges`. `api_token_creation`: `createApiToken`. ' \
                             '`duplicated_pages`: `getBookDuplicatedPages` and `getSeriesDuplicatedPages`. `book_verification`: `getBookVerification` and `review` of `filterBooks`. ' \
                             '`search_by_meaning_state`: `search_by_meaning` in the server settings. It says nothing of the rights of the user.'
              }
            }
          },
          User: {
            type: :object, required: %w[ id email_address role name locale automatic_locale ],
            properties: {
              name: { type: :string, nullable: true, description: 'What other readers see with what the user shares with them. Null until the user chooses one.' },
              id: { type: :integer, format: :int64 }, email_address: { type: :string }, role: { type: :string, enum: User.roles.keys },
              locale: { type: :string, description: 'Language of the texts sent by the server' },
              automatic_locale: { type: :boolean, description: 'True when the user never chose a language: `locale` then follows the `Accept-Language` header' }
            }
          },
          AccountUpdate: {
            type: :object, description: 'An omitted or null field keeps its current value.',
            properties: { locale: { type: :string, enum: [ 'auto', *I18n.available_locales.map(&:to_s) ], description: '`auto` clears the choice' },
                          name: { type: :string, maxLength: 40, description: 'Shown to other readers with what the user shares, and needed to share. An empty name removes it, unless something is shared.' } }
          },
          ApiToken: {
            type: :object, required: %w[ id name current created_at last_used_at revoked_at ],
            properties: {
              id: { type: :integer, format: :int64 }, name: { type: :string }, current: { type: :boolean, description: 'The token of this request' },
              created_at: { type: :string, format: 'date-time' }, last_used_at: { type: :string, format: 'date-time', nullable: true, description: 'To the minute' },
              revoked_at: { type: :string, format: 'date-time', nullable: true, description: 'Null while the token works' }
            }
          },
          ApiTokenList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/ApiToken' } }, meta: { '$ref' => '#/components/schemas/PageMeta' } }
          },
          ApiTokenCreate: {
            type: :object, required: %w[ name password ],
            properties: { name: { '$ref' => '#/components/schemas/TokenName' }, password: { type: :string, description: 'Current password of the user. Never store it.' } }
          },
          CreatedApiToken: {
            type: :object, required: %w[ token ], allOf: [ { '$ref' => '#/components/schemas/ApiToken' } ],
            properties: { token: { type: :string, description: 'Send it as `Authorization: Bearer <token>`. It is in this answer only.' } }
          },
          SessionCreate: {
            type: :object, required: %w[ email_address password name ],
            properties: { email_address: { type: :string }, password: { type: :string }, name: { '$ref' => '#/components/schemas/TokenName' } }
          },
          TokenName: { type: :string, maxLength: 100, description: "Name of the token in the account's token list, usually the device", example: 'Living room tablet' },
          SessionToken: {
            type: :object, required: %w[ token name ],
            properties: { token: { type: :string, description: 'Send it as `Authorization: Bearer <token>`. It cannot be read again.' }, name: { type: :string } }
          },
          DemoSessionCreate: {
            type: :object, required: %w[ name ],
            properties: { name: { '$ref' => '#/components/schemas/TokenName' } }
          },
          DemoSession: {
            type: :object, required: %w[ token name email_address expires_at ],
            properties: {
              token: { type: :string, description: 'Send it as `Authorization: Bearer <token>`. It cannot be read again.' }, name: { type: :string },
              email_address: { type: :string, description: 'Of the account that was created. No message reaches it, and no password opens it.' },
              expires_at: { type: :string, format: 'date-time', description: 'From then on the account is deleted with all it holds, and the token answers 401' }
            }
          },
          MagicLinkRequest: {
            type: :object, required: %w[ email_address code_challenge ],
            properties: {
              email_address: { type: :string },
              code_challenge: { type: :string, minLength: 43, maxLength: 43, description: 'Unpadded base64url of the SHA-256 of the code verifier' }
            }
          },
          MagicLinkExchange: {
            type: :object, required: %w[ code code_verifier name ],
            properties: {
              code: { type: :string, description: 'The `code` parameter received by the client' },
              code_verifier: { type: :string, minLength: 43, maxLength: 128, description: 'Random, new for every request. Letters, digits, `-`, `.`, `_` and `~`.' },
              name: { '$ref' => '#/components/schemas/TokenName' }
            }
          },
          Library: {
            type: :object, required: %w[ id name slug kind ],
            properties: { id: { type: :integer, format: :int64 }, name: { type: :string }, slug: { type: :string }, kind: { type: :string, enum: Library.kinds.keys } }
          },
          LibraryList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/Library' } }, meta: { '$ref' => '#/components/schemas/PageMeta' } }
          },
          # One flat schema for a book and its tombstone: a oneOf makes some client generators merge both branches with every
          # field required (unless a client opts into wrappers), so only the fields both shapes share are required here.
          Book: {
            type: :object, required: %w[ id updated_at ],
            description: 'A book, or the tombstone of a removed book (`deleted: true`). A tombstone only has `id`, `deleted`, `removed_at` and ' \
                         '`updated_at`; a book has every field except `deleted` and `removed_at`.',
            properties: {
              id: { type: :integer, format: :int64 }, library_id: { type: :integer, format: :int64 }, status: { type: :string, enum: Book.statuses.keys },
              title: { type: :string, nullable: true }, sort_title: { type: :string, nullable: true },
              authors: { type: :array, items: { '$ref' => '#/components/schemas/BookAuthor' } },
              series: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/BookSeries' } ] },
              language: { type: :string, nullable: true }, publisher: { type: :string, nullable: true }, published_on: { type: :string, format: :date, nullable: true },
              isbn: { type: :string, nullable: true }, description: { type: :string, nullable: true }, subjects: { type: :array, items: { type: :string } },
              tags: { type: :array, items: { '$ref' => '#/components/schemas/BookTag' }, description: 'The `subjects`, with the id a book filter names them by (`tag_id`)' },
              format: { type: :string, enum: Book.formats.keys }, file_size: { type: :integer, format: :int64 }, checksum: { type: :string, description: 'SHA-256 of the file' },
              page_count: { type: :integer, nullable: true }, word_count: { type: :integer, nullable: true },
              estimated_reading_minutes: { type: :integer, nullable: true, description: 'For the whole book, at an average pace: what `length` and the `reading_time` sort of a book filter use. ' \
                                                                                        'Null while unknown. `getReadingTime` has the pace of the user.' },
              locked_fields: { type: :array, items: { '$ref' => '#/components/schemas/BookMetadataField' }, description: 'Edited by hand: never replaced by a scan or a lookup' },
              cover: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/BookCover' } ] },
              download_url: { type: :string, description: 'The original file' },
              readable_format: { type: :string, enum: Book.formats.values.uniq - Book::READABLE_FORMATS.keys,
                                 description: 'Format of the file to read in a native client. When it differs from `format`, the file is converted on request: see `readable_file_url`' },
              readable_file_url: { type: :string, description: 'State of the file to read (`getReadableFile`)' },
              audiobook_url: { type: :string, nullable: true, description: 'The audiobook attached to the book (`getAudiobook`), null without one' },
              created_at: { type: :string, format: 'date-time' }, updated_at: { type: :string, format: 'date-time' },
              deleted: { type: :boolean, description: 'Only present, and true, on a tombstone' },
              removed_at: { type: :string, format: 'date-time', description: 'Only present on a tombstone' }
            }
          },
          ReadableFile: {
            type: :object, required: %w[ book_id status format source_checksum checksum file_size download_url error ],
            description: 'The file of a book in a format native clients open: the original EPUB, PDF or CBZ, or a converted copy.',
            properties: {
              book_id: { type: :integer, format: :int64 }, status: { type: :string, enum: ReadableFile.statuses.keys },
              format: { type: :string, enum: Book.formats.values.uniq - Book::READABLE_FORMATS.keys, description: 'Format of the file at `download_url`' },
              source_checksum: { type: :string, description: 'SHA-256 of the original file (`checksum` of the book)' },
              checksum: { type: :string, nullable: true, description: 'SHA-256 of the file at `download_url`; null unless `ready`' },
              file_size: { type: :integer, format: :int64, nullable: true, description: 'Null unless `ready`' },
              download_url: { type: :string, nullable: true, description: 'Null unless `ready`' },
              error: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/ApiErrorDetail' } ], description: 'Null unless `failed`' }
            }
          },
          Audiobook: {
            type: :object, required: %w[ id title author duration status error precision tracks chapters places sentences alignment updated_at ],
            description: 'An audiobook and where each moment of it is in the book. Times are seconds from the start of the first track, as if all tracks were ' \
              'one file. Places are shares of the book, the `totalProgression` of a locator; inside one section they count letters, without spaces and soft hyphens.',
            properties: {
              id: { type: :integer, format: :int64 }, title: { type: :string, nullable: true }, author: { type: :string, nullable: true },
              duration: { type: :number, nullable: true }, status: { type: :string, enum: Audiobook.statuses.keys, description: 'Only `ready` can be played. `pending`: its files are being read' },
              error: { type: :string, nullable: true, enum: [ 'unreadable', 'no_tool', 'missing', nil ] },
              precision: { type: :string, enum: %w[ estimate sentence ], description: '`estimate`: the place comes from the chapters, tell the reader. ' \
                '`sentence`: known around `sentences`, still an estimate far from them' },
              tracks: { type: :array, items: {
                type: :object, required: %w[ url content_type duration size ],
                properties: { url: { type: :string, description: 'Needs the token. Accepts Range' }, content_type: { type: :string }, duration: { type: :number, nullable: true }, size: { type: :integer } }
              } },
              chapters: { type: :array, items: { type: :object, required: %w[ title start ], properties: { title: { type: :string, nullable: true }, start: { type: :number } } } },
              places: { type: :array, description: '`[time, place]`, both growing. Between two of them, the place moves with the time. After the last one, the pages are not read aloud',
                        items: { type: :array, items: { type: :number }, minItems: 2, maxItems: 2 } },
              sentences: { type: :array, description: '`[time, start, end]`: when a sentence starts, and its first and last place. Not every sentence is known',
                           items: { type: :array, items: { type: :number }, minItems: 3, maxItems: 3 } },
              alignment: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/AudiobookAlignment' } ] },
              updated_at: { type: :string, format: 'date-time' }
            }
          },
          AudiobookAttachment: {
            type: :object, required: %w[ audiobook_id ], properties: { audiobook_id: { type: :integer, format: :int64, description: 'From `listUnattachedAudiobooks`' } }
          },
          AudiobookAlignment: {
            type: :object, required: %w[ status share seconds_left error ], description: 'The search for each sentence in the audio, by a transcription server.',
            properties: {
              status: { type: :string, enum: AudiobookAlignment.statuses.keys }, share: { type: :number, description: 'From 0 to 1' },
              seconds_left: { type: :integer, nullable: true, description: 'Null before the first minutes are done' },
              error: { type: :string, nullable: true, enum: [ 'no_match', 'refused', 'unavailable', 'unreadable', nil ] }
            }
          },
          UnattachedAudiobookPage: {
            type: :object, required: %w[ data meta ],
            properties: {
              data: { type: :array, items: {
                type: :object, required: %w[ id library_id title author duration status relative_path updated_at ],
                properties: {
                  id: { type: :integer, format: :int64 }, library_id: { type: :integer, format: :int64 }, title: { type: :string, nullable: true }, author: { type: :string, nullable: true },
                  duration: { type: :number, nullable: true }, status: { type: :string, enum: %w[ pending ready ] },
                  relative_path: { type: :string, description: 'The M4B file, or the folder of MP3 files, in its library' }, updated_at: { type: :string, format: 'date-time' }
                }
              } },
              meta: { '$ref' => '#/components/schemas/PageMeta' }
            }
          },
          AssistantState: {
            type: :object, required: %w[ available askable status retry_at done total ],
            description: 'What the reading assistant is doing about this. The admin turns it on, everything else works without it.',
            properties: {
              available: { type: :boolean, description: 'The admin turned the assistant on. When false, do not mention it' },
              askable: { type: :boolean, description: 'There is something to ask it for' },
              status: { type: :string, enum: %w[ idle waiting failed unavailable ], description: '`waiting`: at work, read this again in a few seconds. ' \
                '`failed`: no usable answer to the last request. `unavailable`: it could not be reached after several tries' },
              retry_at: { type: :string, format: 'date-time', nullable: true, description: 'While `waiting`: the model is busy, the next try is at this time' },
              done: { type: :integer, nullable: true, description: 'Parts of the book summed up; null for a character' },
              total: { type: :integer, nullable: true, description: 'Parts of the book read; null for a character' }
            }
          },
          BookRecap: {
            type: :object, required: %w[ book_id title series_position started stopped_in excerpt summary chapters assistant ],
            properties: {
              book_id: { type: :integer, format: :int64 }, title: { type: :string, nullable: true }, series_position: { type: :number, nullable: true },
              started: { type: :boolean, description: 'False until the user reads past the first page' },
              stopped_in: { type: :string, nullable: true, description: 'Title of the chapter where the user stopped' },
              excerpt: { type: :array, items: { type: :string }, description: 'The last paragraphs before the position, plain text' },
              summary: { type: :string, nullable: true, description: 'The story so far, written by the assistant. Plain text that can be wrong: say so' },
              chapters: { type: :array, description: 'Chapters read, in order', items: {
                type: :object, required: %w[ title href complete summary ],
                properties: { title: { type: :string, nullable: true }, href: { type: :string }, complete: { type: :boolean, description: 'False for the chapter being read' },
                              summary: { type: :string, nullable: true, description: 'Written by the assistant' } }
              } },
              assistant: { '$ref' => '#/components/schemas/AssistantState' }
            }
          },
          Recap: {
            description: 'The story so far of a book, up to the position of the user.',
            allOf: [ { '$ref' => '#/components/schemas/BookRecap' }, {
              type: :object, required: %w[ highlights earlier_volumes ],
              properties: {
                highlights: { type: :array, items: { '$ref' => '#/components/schemas/Highlight' }, description: 'The last three among the pages read' },
                earlier_volumes: { type: :array, items: { '$ref' => '#/components/schemas/BookRecap' }, description: 'Volumes of the series before this one, once finished; `excerpt` is how each ended' }
              }
            } ]
          },
          CharacterName: {
            type: :object, required: %w[ name full_name recent earlier_volume ],
            properties: {
              name: { type: :string, description: 'As the book writes it most; the `name` parameter of `getCharacter`' }, full_name: { type: :string, nullable: true },
              recent: { type: :boolean, description: 'Named in the latest pages' }, earlier_volume: { type: :boolean, description: 'Only named in earlier volumes of the series' }
            }
          },
          CharacterNameList: {
            type: :object, required: %w[ data ], properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/CharacterName' } } }
          },
          Character: {
            type: :object, required: %w[ name full_name also_written description assistant data meta ],
            properties: {
              name: { type: :string }, full_name: { type: :string, nullable: true },
              also_written: { type: :array, items: { type: :string }, description: 'Other names this one shares a part with, such as `Mr. Bennet` for `Bennet`' },
              description: { type: :string, nullable: true, description: 'Who this is so far, written by the assistant. Plain text that can be wrong: say so' },
              assistant: { '$ref' => '#/components/schemas/AssistantState' },
              data: { type: :array, description: 'Passages, first appearance first', items: {
                type: :object, required: %w[ book_id chapter page text ],
                properties: { book_id: { type: :integer, format: :int64, description: 'This book, or an earlier volume of the series' }, chapter: { type: :string, nullable: true },
                              page: { type: :integer, nullable: true, description: 'PDF only' }, text: { type: :string } }
              } },
              meta: { '$ref' => '#/components/schemas/PageMeta' }
            }
          },
          KoreaderSync: {
            type: :object, required: %w[ enabled server_address username password_created_at last_used_at last_device ],
            properties: {
              enabled: { type: :boolean, description: 'Whether a KOReader password exists' },
              server_address: { type: :string, description: 'The custom sync server to type in KOReader' },
              username: { type: :string, description: 'The email address of the account' },
              password_created_at: { type: :string, format: 'date-time', nullable: true },
              last_used_at: { type: :string, format: 'date-time', nullable: true, description: 'Last request of a device, to the minute' },
              last_device: { type: :string, nullable: true, description: 'Name KOReader gives the device of the latest position' }
            }
          },
          KoreaderPassword: {
            type: :object, required: %w[ password ],
            allOf: [ { '$ref' => '#/components/schemas/KoreaderSync' } ],
            properties: { password: { type: :string, pattern: '^[a-z]{16}$' } }
          },
          BookAuthor: {
            type: :object, required: %w[ id name sort_name role ],
            properties: { id: { type: :integer, format: :int64 }, name: { type: :string }, sort_name: { '$ref' => '#/components/schemas/AuthorSortName' },
                          role: { type: :string, description: 'Free text, usually `author`' } }
          },
          AuthorSortName: { type: :string, example: 'Austen, Jane', description: 'To order authors: as the book file states it, otherwise derived from the name' },
          SeriesSortName: { type: :string, example: 'Rougon-Macquart', description: 'To order series: the name without its leading article' },
          BookSeries: {
            type: :object, required: %w[ id name sort_name position ],
            properties: { id: { type: :integer, format: :int64 }, name: { type: :string }, sort_name: { '$ref' => '#/components/schemas/SeriesSortName' },
                          position: { type: :number, format: :double, nullable: true } }
          },
          BookTag: { type: :object, required: %w[ id name ], properties: { id: { type: :integer, format: :int64 }, name: { type: :string } } },
          BookCover: {
            type: :object, required: %w[ full_url medium_url thumb_url ], description: 'The URLs change when the image does: a client can keep it as long as they stay the same.',
            properties: { full_url: { type: :string, description: 'The original image' }, medium_url: { type: :string, description: 'WebP, fits in 400x600 pixels' },
                          thumb_url: { type: :string, description: 'WebP, fits in 200x300 pixels' } }
          },
          BookMetadataField: { type: :string, enum: %w[ title sort_title authors series series_position language publisher published_on isbn description tags cover ] },
          BookUpdate: {
            type: :object, description: 'An omitted or null field keeps its current value; an empty string or list clears it. Edited fields are locked.',
            properties: {
              title: { type: :string, nullable: true, description: 'Cannot be cleared' }, sort_title: { type: :string, nullable: true, description: 'Derived from the title when empty' },
              authors: { type: :array, nullable: true, items: { '$ref' => '#/components/schemas/BookAuthorInput' }, description: 'The whole list, in display order' },
              series_name: { type: :string, nullable: true, description: 'Clearing it clears the position too' },
              series_position: { type: :string, nullable: true, example: '1.5' },
              language: { type: :string, nullable: true, description: 'ISO 639-1 code', example: 'en' }, publisher: { type: :string, nullable: true },
              published_on: { type: :string, nullable: true, description: 'ISO 8601 date, not in the future', example: '1815-12-23' },
              isbn: { type: :string, nullable: true, description: 'ISBN-10 or ISBN-13' }, description: { type: :string, nullable: true },
              subjects: { type: :array, nullable: true, items: { type: :string }, description: 'The whole list' },
              unlock: { type: :array, nullable: true, items: { '$ref' => '#/components/schemas/BookMetadataField' }, description: 'Fields scans and lookups may update again; their values are kept' },
              from_review: { type: :boolean, nullable: true, description: 'True for a suggestion of `listReviews` edited before it is accepted: once the values are saved, the book leaves the queue' }
            }
          },
          BookAuthorInput: {
            type: :object, required: %w[ name ],
            properties: { name: { type: :string }, role: { type: :string, nullable: true, description: '`author` when omitted' } }
          },
          BookEnrichment: {
            type: :object, required: %w[ book_id running enriched_at ],
            properties: {
              book_id: { type: :integer, format: :int64 }, running: { type: :boolean, description: 'A lookup is running now; false while it is queued or waits for a rate-limited source' },
              enriched_at: { type: :string, format: 'date-time', nullable: true, description: 'End of the last lookup, whether or not it found anything' }
            }
          },
          UploadResult: {
            type: :object, required: %w[ status message book ],
            properties: { status: { type: :string, enum: %w[ created duplicate ] }, message: { type: :string }, book: { '$ref' => '#/components/schemas/Book' } }
          },
          DuplicateGroup: {
            type: :object, required: %w[ id kind resolution kept_book_id resolved_at updated_at books ],
            properties: {
              id: { type: :integer, format: :int64 }, kind: { type: :string, enum: DuplicateGroup.kinds.keys, description: 'Identical files, or the same ISBN or title' },
              resolution: { type: :string, enum: DuplicateGroup.resolutions.keys }, kept_book_id: { type: :integer, format: :int64, nullable: true },
              resolved_at: { type: :string, format: 'date-time', nullable: true }, updated_at: { type: :string, format: 'date-time' },
              books: { type: :array, items: { '$ref' => '#/components/schemas/BookFile' } }
            }
          },
          BookFile: { type: :object, required: %w[ book relative_path writable ], properties: book_file },
          DuplicateGroupList: list_of.call('DuplicateGroup'),
          DuplicateGroupKeep: { type: :object, required: %w[ book_id ], properties: { book_id: { type: :integer, format: :int64, description: 'A book of the group' } } },
          DuplicateGroupKeepOnlyResult: {
            type: :object, required: %w[ kept_book_id trashed_book_ids skipped_book_ids ],
            properties: { kept_book_id: { type: :integer, format: :int64 }, trashed_book_ids: ids,
                          skipped_book_ids: ids.merge(description: 'Left in place: their library is read-only, or their file could not be moved') }
          },
          Review: {
            type: :object, required: %w[ id book relative_path writable new_path suggestion ],
            properties: { id: { type: :integer, format: :int64, description: 'The id of the book' } }.merge(book_file,
              new_path: { type: :string, nullable: true, description: 'Where the file moves once accepted; null when it stays in place' },
              suggestion: { '$ref' => '#/components/schemas/ReviewSuggestion' })
          },
          ReviewSuggestion: {
            type: :object, description: 'A null or empty field suggests nothing.',
            required: %w[ title authors series series_position language isbn publisher confidence confirmed_by ],
            properties: {
              title: { type: :string, nullable: true }, authors: { type: :array, items: { type: :string } }, series: { type: :string, nullable: true },
              series_position: { type: :number, format: :double, nullable: true }, language: { type: :string, nullable: true }, isbn: { type: :string, nullable: true },
              publisher: { type: :string, nullable: true }, confidence: { type: :string, enum: AiIdentification::CONFIDENCES },
              confirmed_by: { type: :string, nullable: true, description: 'The catalogue that confirmed it, such as `open_library`' }
            }
          },
          ReviewList: list_of.call('Review'),
          ReviewAcceptAll: { type: :object, required: %w[ book_ids ], properties: { book_ids: ids.merge(maxItems: Api::V1::ReviewsController::MAX_ACCEPTED) } },
          ReviewAcceptAllResult: {
            type: :object, required: %w[ accepted_book_ids refused_book_ids ],
            properties: { accepted_book_ids: ids, refused_book_ids: ids.merge(description: 'Still in the queue: their values could not be saved') }
          },
          ProblemFile: {
            type: :object, required: %w[ id book relative_path writable reason reason_code detail repairable repairing analyzed_at ],
            properties: { id: { type: :integer, format: :int64, description: 'The id of the book' } }.merge(book_file,
              reason: { type: :string, nullable: true, description: 'In the language of the user' },
              reason_code: { type: :string, nullable: true, example: 'pdf_malformed', description: 'Stable key of the reason; null for an unexpected error. New ones may appear.' },
              detail: { type: :string, nullable: true, description: 'Technical detail, when the reason is a generic one' },
              repairable: { type: :boolean, description: 'A damaged PDF that can be repaired' },
              repairing: { type: :boolean, description: 'Its repair is queued or running' }, analyzed_at: { type: :string, format: 'date-time', nullable: true })
          },
          ProblemFileList: list_of.call('ProblemFile'),
          QueuedCount: { type: :object, required: %w[ queued_count ], properties: { queued_count: { type: :integer } } },
          EpubIssue: {
            type: :object, required: %w[ code entry detail ],
            properties: { code: { type: :string, enum: %w[ encoding_declaration broken_toc_link missing_language ] },
                          entry: { type: :string, description: 'File inside the EPUB' }, detail: { type: :string } }
          },
          EpubDiagnosis: {
            type: :object, required: %w[ book_id issues ],
            properties: { book_id: { type: :integer, format: :int64 }, issues: epub_issues }
          },
          EpubRepair: {
            type: :object, required: %w[ id book_id book_title status error issues fixes remaining created_at updated_at ],
            properties: {
              id: { type: :integer, format: :int64 }, book_id: { type: :integer, format: :int64 }, book_title: { type: :string, nullable: true },
              status: { type: :string, enum: EpubRepair::STATUSES }, error: { type: :string, nullable: true, description: 'Why it failed; the original file is untouched' },
              issues: epub_issues, fixes: epub_issues, remaining: epub_issues,
              created_at: { type: :string, format: 'date-time' }, updated_at: { type: :string, format: 'date-time' }
            }
          },
          EpubRepairList: list_of.call('EpubRepair'),
          PdfRepair: {
            type: :object, required: %w[ book_id running repairable ],
            properties: { book_id: { type: :integer, format: :int64 }, running: { type: :boolean, description: 'Queued or being repaired' },
                          repairable: { type: :boolean, description: 'The file is still damaged and can be repaired' } }
          },
          FileBackup: {
            type: :object, required: %w[ id file_size changes restored_at created_at ],
            properties: {
              id: { type: :integer, format: :int64 }, file_size: { type: :integer, format: :int64 },
              changes: { type: :array, items: { '$ref' => '#/components/schemas/FileBackupChange' }, description: 'What was written into the file after this copy was made' },
              restored_at: { type: :string, format: 'date-time', nullable: true }, created_at: { type: :string, format: 'date-time' }
            }
          },
          FileBackupChange: {
            type: :object, required: %w[ field old_value new_value ],
            properties: { field: { type: :string, enum: BookChange::FIELDS }, old_value: { type: :string, nullable: true }, new_value: { type: :string, nullable: true } }
          },
          FileBackupList: list_of.call('FileBackup'),
          BookChange: {
            type: :object, required: %w[ id field old_value new_value source file_backup_id created_at ],
            properties: {
              id: { type: :integer, format: :int64 }, field: { type: :string, example: 'title', description: "One of #{BookChange::FIELDS.map { |field| "`#{field}`" }.join(', ')}. New fields may appear." },
              old_value: { type: :string, nullable: true, description: 'As people read it: names separated by commas for authors and tags, 500 characters at most for a description. Null when there was none' },
              new_value: { type: :string, nullable: true, description: 'Same format. Null when the field was cleared' },
              source: { type: :string, example: 'user', description: "Who or what wrote it: `user` (an admin), `file`, `path` (the file name), `ai`, a catalogue (`open_library`, `google_books`, `bnf`) or the way an ISBN was found (`isbn_text`, `isbn_barcode`, `ocr`, `cover_match`). New sources may appear." },
              file_backup_id: { type: :integer, format: :int64, nullable: true, description: 'The version of the file from before this change, to give to `restoreFileBackup`. Several changes written together share it. Null when there is nothing to restore: the change was not written into the file, or the library is read-only.' },
              created_at: { type: :string, format: 'date-time' }
            }
          },
          BookChangeList: list_of.call('BookChange'),
          BookVerification: {
            type: :object, required: %w[ book_id verified verified_at needs_review ],
            properties: {
              book_id: { type: :integer, format: :int64 },
              verified: { type: :boolean, description: 'The title and authors were confirmed by a catalogue, the ISBN of the file or an admin, no suggestion waits for an answer, and the file holds the confirmed values at its place in the library. Never true in a read-only library.' },
              verified_at: { type: :string, format: 'date-time', nullable: true, description: 'Null unless `verified`' },
              needs_review: { type: :boolean, description: 'A suggestion waits in the review queue, or the title or authors are a guess' }
            }
          },
          BookReviewState: { type: :string, enum: LibrariesController::REVIEW_FILTERS },
          DuplicatedPage: {
            type: :object, required: %w[ page repeated volumes ],
            properties: {
              page: { type: :integer, minimum: 1, description: 'The `position` of a Locator' }, repeated: { type: :boolean, description: 'It is several times in this book' },
              volumes: { type: :integer, nullable: true, description: 'Number of volumes of the series that have this page among their pages, when it is one of the first or last three here: often credits or an advertisement. Null otherwise.' }
            }
          },
          DuplicatedPageList: { type: :object, required: %w[ data ], properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/DuplicatedPage' }, description: 'In the order of the book' } } },
          SeriesDuplicatedPages: {
            type: :object, required: %w[ data ],
            properties: { data: { type: :array, description: 'Only the volumes with duplicated pages, in the order of the series', items: { '$ref' => '#/components/schemas/VolumeDuplicatedPages' } } }
          },
          VolumeDuplicatedPages: {
            type: :object, required: %w[ book_id title pages ],
            properties: { book_id: { type: :integer, format: :int64 }, title: { type: :string, description: 'The file name when the book has no title' },
                          pages: { type: :array, items: { '$ref' => '#/components/schemas/DuplicatedPage' } } }
          },
          FileRestoreCreate: { type: :object, required: %w[ file_backup_id ], properties: { file_backup_id: { type: :integer, format: :int64 } } },
          BulkOperationType: { type: :string, enum: BulkOperation::ACTIONS },
          BulkOperationCreate: {
            type: :object, required: %w[ operation book_ids ],
            description: 'Each operation needs its own fields, and ignores the others. An empty string or list clears the field on every book.',
            properties: {
              operation: { '$ref' => '#/components/schemas/BulkOperationType' }, book_ids: ids.merge(maxItems: BulkOperation::MAX_BOOKS, description: 'Unknown books are ignored'),
              series_name: { type: :string, nullable: true, description: 'For `set_series`' },
              number: { type: :boolean, nullable: true, description: 'For `set_series`: also number the books, in the order of `book_ids`' },
              authors: { type: :array, nullable: true, items: { type: :string }, description: 'For `set_authors` and `add_author`' },
              language: { type: :string, nullable: true, description: 'For `set_language`: ISO 639-1 code' },
              tags: { type: :array, nullable: true, items: { type: :string }, description: 'For `add_tags` and `remove_tags`' },
              collection_id: { type: :integer, format: :int64, nullable: true, description: 'For `add_to_collection`: one of the user\'s own collections' },
              library_id: { type: :integer, format: :int64, nullable: true, description: 'For `move_to_library`: the library the files move to' }
            }
          },
          BulkOperation: {
            type: :object, required: %w[ id operation status book_count succeeded_count failed_count failures finished_at created_at ],
            properties: {
              id: { type: :integer, format: :int64 }, operation: { '$ref' => '#/components/schemas/BulkOperationType' },
              status: { type: :string, enum: BulkOperation.statuses.keys }, book_count: { type: :integer }, succeeded_count: { type: :integer }, failed_count: { type: :integer },
              failures: { type: :array, items: { '$ref' => '#/components/schemas/BulkOperationFailure' } },
              finished_at: { type: :string, format: 'date-time', nullable: true }, created_at: { type: :string, format: 'date-time' }
            }
          },
          BulkOperationFailure: {
            type: :object, required: %w[ book_id title error ],
            properties: { book_id: { type: :integer, format: :int64, nullable: true }, title: { type: :string, nullable: true }, error: { type: :string } }
          },
          BookList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/Book' } }, meta: { '$ref' => '#/components/schemas/SyncMeta' } }
          },
          BookPage: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/Book' } }, meta: { '$ref' => '#/components/schemas/PageMeta' } }
          },
          BookSearchPage: list_of.call('BookSearchResult'),
          BookSearchResult: {
            type: :object, required: %w[ book passages ],
            properties: {
              book: { '$ref' => '#/components/schemas/Book' },
              passages: {
                type: :array, maxItems: Search::Passages::SIZE, items: { '$ref' => '#/components/schemas/Locator' },
                description: 'Where the words are in the text, in reading order: the best few, not all. `title` is the chapter. `text` is what to show, and the anchor to open the book at: ' \
                             'docs/decisions/0004-text-anchor.md. A PDF has `locations.position`, the page. MOBI and AZW3 have `section/<index>` as `href`: look for the text in the converted file. ' \
                             'Empty when only the details of the book match, or when no page read by the user does.'
              }
            }
          },
          ClosestBooks: {
            type: :object, required: %w[ by data ],
            properties: {
              by: { type: :string, example: 'meaning', description: "`meaning` (what the text says, in any language) or `words` (some of the words, in the title, authors, series, description or subjects), when the server has no embedding model or it does not answer" },
              data: { type: :array, maxItems: Search::Closest::SIZE, items: { '$ref' => '#/components/schemas/ClosestBook' }, description: 'Closest first' }
            }
          },
          ClosestBook: {
            type: :object, required: %w[ book kind text section ],
            properties: {
              book: { '$ref' => '#/components/schemas/Book' },
              kind: { type: :string, example: 'passage', description: 'What matched: `about` (the description or the subjects), `opening` (how the book begins), `passage` (a page this user has read) or `words`. New kinds may appear.' },
              text: { type: :string, nullable: true, description: 'Excerpt of what matched. Never a page the user has not read, beyond the opening. Null when the title and the author matched.' },
              section: { type: :string, nullable: true, description: 'Title of the chapter of an opening or a passage' }
            }
          },
          LibraryMap: {
            type: :object, required: %w[ columns data ],
            properties: {
              columns: { type: :integer, example: LibraryMap::COLUMNS, description: 'Width of the map, in areas' },
              data: { type: :array, items: { '$ref' => '#/components/schemas/LibraryMapArea' }, description: 'From the top left, row by row' }
            }
          },
          LibraryMapArea: {
            type: :object, required: %w[ id name subjects row column books_count read_count book_ids close_to ],
            properties: {
              id: { type: :integer, format: :int64 }, name: { type: :string, example: 'Detective and mystery stories', description: 'For people, in the language of the account' },
              subjects: { type: :array, items: { type: :string }, description: 'What sets its books apart from the others; may be empty' },
              row: { type: :integer, minimum: 0 }, column: { type: :integer, minimum: 0 },
              books_count: { type: :integer }, read_count: { type: :integer, description: 'How many of them the user has read' },
              book_ids: { type: :array, maxItems: LibraryMap::COVERS, items: { type: :integer, format: :int64 }, description: 'Its most typical books' },
              close_to: { type: :array, items: { type: :integer, format: :int64 }, description: 'The other areas, closest first' }
            }
          },
          Series: {
            type: :object, required: %w[ id name sort_name books_count cover ],
            properties: {
              id: { type: :integer, format: :int64 }, name: { type: :string }, sort_name: { '$ref' => '#/components/schemas/SeriesSortName' }, books_count: { type: :integer },
              cover: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/BookCover' } ], description: 'Cover of the first volume' }
            }
          },
          SeriesList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/Series' } }, meta: { '$ref' => '#/components/schemas/PageMeta' } }
          },
          Author: {
            type: :object, required: %w[ id name sort_name books_count ],
            properties: { id: { type: :integer, format: :int64 }, name: { type: :string }, sort_name: { '$ref' => '#/components/schemas/AuthorSortName' }, books_count: { type: :integer } }
          },
          AuthorList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/Author' } }, meta: { '$ref' => '#/components/schemas/PageMeta' } }
          },
          Shelf: {
            type: :object, required: %w[ id name description books_count series_count ],
            properties: { id: { type: :string, example: 'recently_added', description: 'Stable; more shelves may be added later' },
                          name: { type: :string, description: "In the user's language" }, description: { type: :string, description: "In the user's language" },
                          books_count: { type: :integer }, series_count: { type: :integer, description: 'Series its books are in' } }
          },
          ShelfList: {
            type: :object, required: %w[ data ], properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/Shelf' } } }
          },
          BookFormat: { type: :string, enum: Book.formats.keys },
          BookLength: { type: :string, enum: BookFilter::LENGTHS, description: 'Estimated reading time: under 2 hours, 2 to 6 hours, over 6 hours' },
          ReadStatusFilter: { type: :string, enum: ReadStatusFilter::FILTERS, description: "The user's own read status; `none` for books without one" },
          BookSort: { type: :string, enum: BookFilter::SORTS },
          SortDirection: { type: :string, enum: BookFilter::DIRECTIONS },
          BookFilter: {
            type: :object, required: book_filter.keys.map(&:to_s), properties: book_filter,
            description: 'The query parameters of `filterBooks`. An empty list or a null field does not filter.'
          },
          BookFilterInput: {
            type: :object, properties: book_filter.transform_values(&nullable), description: 'An omitted or null field does not filter.'
          },
          SavedFilter: {
            type: :object, required: %w[ id name filter stale created_at updated_at ],
            properties: {
              id: { type: :integer, format: :int64 }, name: { type: :string }, filter: { '$ref' => '#/components/schemas/BookFilter' },
              stale: { type: :boolean, description: 'True when a library, author or series of the filter no longer exists' },
              created_at: { type: :string, format: 'date-time' }, updated_at: { type: :string, format: 'date-time' }
            }
          },
          SavedFilterList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/SavedFilter' } }, meta: { '$ref' => '#/components/schemas/PageMeta' } }
          },
          SavedFilterCreate: {
            type: :object, required: %w[ name filter ],
            properties: { name: { type: :string, maxLength: 100, description: 'Unique per user, ignoring case' }, filter: { '$ref' => '#/components/schemas/BookFilterInput' } }
          },
          SavedFilterUpdate: {
            type: :object, required: %w[ name ], properties: { name: { type: :string, maxLength: 100, description: 'Unique per user, ignoring case' } }
          },
          StatsPeriod: { type: :string, enum: ReadingStats::PERIODS, description: 'The last 7 days, 30 days or 12 months, today included, or everything' },
          ReadingStats: {
            type: :object, required: %w[ period books_finished seconds pages streak granularity buckets ],
            properties: {
              period: { '$ref' => '#/components/schemas/StatsPeriod' }, books_finished: { type: :integer },
              seconds: { type: :integer, format: :int64, description: 'Reading time; sessions of several devices that overlap add up' }, pages: { type: :integer },
              streak: { type: :integer, description: 'Consecutive days with reading, whatever the period, ending today or yesterday' },
              granularity: { type: :string, enum: %w[ day month year ], description: 'What one bucket covers' },
              buckets: { type: :array, items: { '$ref' => '#/components/schemas/ReadingStatsBucket' }, description: 'Oldest first, zero-filled' }
            }
          },
          ReadingStatsBucket: {
            type: :object, required: %w[ date seconds ],
            properties: { date: { type: :string, format: :date, description: 'First day of the bucket' }, seconds: { type: :integer, format: :int64 } }
          },
          ReadBook: {
            type: :object, required: %w[ id title authors cover seconds ], description: 'A book read in the period; it may have been removed from its library since.',
            properties: {
              id: { type: :integer, format: :int64 }, title: { type: :string, description: 'The file name when the book has no title' },
              authors: { type: :array, items: { '$ref' => '#/components/schemas/BookAuthor' } },
              cover: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/BookCover' } ] },
              seconds: { type: :integer, format: :int64, description: 'Reading time in the period' }
            }
          },
          ReadBookList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/ReadBook' } }, meta: { '$ref' => '#/components/schemas/PageMeta' } }
          },
          ReadingYearList: {
            type: :object, required: %w[ data ],
            properties: {
              data: { type: :array, items: {
                type: :object, required: %w[ year current ],
                properties: { year: { type: :integer }, current: { type: :boolean, description: 'The year is not over' } }
              } }
            }
          },
          ReadingYear: {
            type: :object, required: %w[ year current seconds books_count books_finished longest_evening authors finished also_read_count also_read marked_read_count marked_read ],
            properties: {
              year: { type: :integer }, current: { type: :boolean, description: 'The year is not over' },
              seconds: { type: :integer, format: :int64, description: 'Reading time of the sessions started in the year' },
              books_count: { type: :integer, description: 'Books with reading time in the year' },
              books_finished: { type: :integer, description: 'Books whose last page was first reached in the year' },
              longest_evening: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/ReadingEvening' } ], description: 'Null when no evening had 15 minutes of reading' },
              authors: { type: :array, items: { '$ref' => '#/components/schemas/ReadingYearAuthor' }, description: 'Most reading time first, 5 at most' },
              finished: { type: :array, items: { '$ref' => '#/components/schemas/FinishedBook' }, description: 'In the order they were finished' },
              also_read_count: { type: :integer },
              also_read: { type: :array, items: { '$ref' => '#/components/schemas/ReadingYearBook' }, description: 'Books with reading time, neither finished nor marked as read in the year. Most time first, 12 at most' },
              marked_read_count: { type: :integer },
              marked_read: { type: :array, items: { '$ref' => '#/components/schemas/ReadingYearBook' }, description: 'Books marked as read in the year without their last page being read here; not in `books_finished`. Latest first, 12 at most' }
            }
          },
          ReadingEvening: {
            type: :object, required: %w[ date seconds books ], description: 'Reading from 18:00 to 05:00 the next morning',
            properties: {
              date: { type: :string, format: :date }, seconds: { type: :integer, format: :int64 },
              books: { type: :array, items: { '$ref' => '#/components/schemas/ReadingYearBook' }, description: 'Most time first' }
            }
          },
          ReadingYearAuthor: {
            type: :object, required: %w[ id name sort_name seconds ],
            properties: { id: { type: :integer, format: :int64 }, name: { type: :string }, sort_name: { '$ref' => '#/components/schemas/AuthorSortName' }, seconds: { type: :integer, format: :int64 } }
          },
          ReadingYearBook: { type: :object, required: %w[ id title authors cover ], description: 'It may have been removed from its library since.', properties: year_book },
          FinishedBook: {
            type: :object, required: %w[ id title authors cover finished_on ], description: 'It may have been removed from its library since.',
            properties: year_book.merge(finished_on: { type: :string, format: :date })
          },
          Locator: {
            type: :object, description: 'Readium Locator; `href` or `locations` is required, 10 KB at most, or 32 KB for a highlight. See docs/decisions/0001-web-reader.md',
            properties: {
              href: { type: :string, nullable: true }, type: { type: :string, nullable: true }, title: { type: :string, nullable: true },
              locations: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/LocatorLocations' } ] },
              text: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/LocatorText' } ] }
            }
          },
          LocatorLocations: {
            type: :object,
            properties: {
              progression: { type: :number, format: :double, nullable: true, description: '0 to 1, inside the resource' },
              totalProgression: { type: :number, format: :double, nullable: true, description: '0 to 1, inside the whole book: the field every client reads and writes' },
              position: { type: :integer, nullable: true }, fragments: { type: :array, nullable: true, items: { type: :string } },
              cfi: { type: :string, nullable: true, description: 'EPUB CFI written by the web reader; other clients may ignore it' }
            }
          },
          LocatorText: {
            type: :object,
            description: 'The words at this place. For a highlight they are its anchor: docs/decisions/0004-text-anchor.md',
            properties: {
              before: { type: :string, nullable: true, description: 'The text just before, about 200 characters' },
              highlight: { type: :string, nullable: true, description: 'The highlighted text' },
              after: { type: :string, nullable: true, description: 'The text just after, about 200 characters' }
            }
          },
          Progress: {
            type: :object, required: %w[ book_id locator percentage device_name read_at updated_at ],
            properties: {
              book_id: { type: :integer, format: :int64 }, locator: { '$ref' => '#/components/schemas/Locator' },
              percentage: { type: :number, format: :double, minimum: 0, maximum: 1 }, device_name: { type: :string, nullable: true },
              read_at: { type: :string, format: 'date-time', description: 'When the position was read. The latest one wins between devices.' },
              updated_at: { type: :string, format: 'date-time', description: 'When the server last changed it: the time for `updated_since`' },
              other: { description: 'Only in the answer to `updateBookProgress`, when the request has `known_at`: the position of another device ' \
                                    'that this one replaced, or that was kept because it was read later. Offer it to the reader.',
                       allOf: [ { '$ref' => '#/components/schemas/OtherPosition' } ] }
            }
          },
          OtherPosition: {
            type: :object, required: %w[ locator percentage device_name read_at ],
            properties: {
              locator: { '$ref' => '#/components/schemas/Locator' }, percentage: { type: :number, format: :double, minimum: 0, maximum: 1 },
              device_name: { type: :string, nullable: true }, read_at: { type: :string, format: 'date-time' }
            }
          },
          ProgressUpdate: {
            type: :object, required: %w[ locator percentage ],
            properties: { locator: { '$ref' => '#/components/schemas/Locator' }, percentage: { type: :number, format: :double, minimum: 0, maximum: 1 },
                          device_name: { type: :string, maxLength: 100, nullable: true },
                          read_at: { type: :string, format: 'date-time', nullable: true,
                                     description: 'When the position was read, for one sent later. Default: now. Never in the future. An older position than the stored one does not replace it.' },
                          known_at: { type: :string, format: 'date-time', nullable: true,
                                      description: 'The `read_at` of the last position this device received from the server. With it, the answer has `other` when another device read since.' },
                          trail: { type: :array, maxItems: ClientTimes::MAX_TRAIL, nullable: true,
                                   description: 'Positions read offline before this one, oldest first, one per minute at most. They only count as reading time. Sent twice, they count once.',
                                   items: { type: :object, required: %w[ percentage read_at ],
                                            properties: { percentage: { type: :number, format: :double, minimum: 0, maximum: 1 }, read_at: { type: :string, format: 'date-time' },
                                                          position: { type: :integer, nullable: true, description: 'Page, in PDF and comics' } } } } }
          },
          ProgressList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/Progress' } }, meta: { '$ref' => '#/components/schemas/SyncMeta' } }
          },
          AdminUser: {
            type: :object, required: %w[ id email_address role disabled created_at ],
            properties: { id: { type: :integer, format: :int64 }, email_address: { type: :string }, role: { type: :string, enum: User.roles.keys },
                          disabled: { type: :boolean, description: 'A disabled user cannot sign in, and their tokens answer 401' },
                          created_at: { type: :string, format: 'date-time' } }
          },
          AdminUserList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/AdminUser' } }, meta: { '$ref' => '#/components/schemas/PageMeta' } }
          },
          AdminUserCreate: {
            type: :object, required: %w[ email_address role ],
            properties: { email_address: { type: :string }, role: { type: :string, enum: User.roles.keys } }
          },
          AdminUserUpdate: {
            type: :object, description: 'An omitted or null field keeps its current value.',
            properties: { role: { type: :string, enum: User.roles.keys } }
          },
          AdminUserInvitation: {
            type: :object, required: %w[ user invitation_url can_send_email ],
            properties: {
              user: { '$ref' => '#/components/schemas/AdminUser' },
              invitation_url: { type: :string, description: 'Single-use web link where the new user chooses a password, valid 7 days. It cannot be read again.' },
              can_send_email: { type: :boolean, description: 'Whether the server can email the invitation (`sendUserInvitation`)' }
            }
          },
          AdminLibrary: {
            type: :object, required: %w[ id name slug kind path writable last_scanned_at book_counts created_at updated_at ],
            properties: {
              id: { type: :integer, format: :int64 }, name: { type: :string }, slug: { type: :string }, kind: { type: :string, enum: Library.kinds.keys },
              path: { type: :string, description: 'Folder on the server' }, writable: { type: :boolean, description: 'Always true for a managed library' },
              last_scanned_at: { type: :string, format: 'date-time', nullable: true }, book_counts: { '$ref' => '#/components/schemas/LibraryBookCounts' },
              created_at: { type: :string, format: 'date-time' }, updated_at: { type: :string, format: 'date-time' }
            }
          },
          LibraryBookCounts: {
            type: :object, required: Book.statuses.keys, description: 'Number of books by status',
            properties: Book.statuses.keys.to_h { |status| [ status, { type: :integer } ] }
          },
          AdminLibraryList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/AdminLibrary' } }, meta: { '$ref' => '#/components/schemas/PageMeta' } }
          },
          AdminLibraryCreate: {
            type: :object, required: %w[ name kind ],
            properties: {
              name: { type: :string }, kind: { type: :string, enum: Library.kinds.keys },
              path: { type: :string, description: 'Required for an external library: an existing folder inside the allowed roots. Ignored for a managed one.' },
              writable: { type: :boolean, description: 'External libraries only, false by default' }
            }
          },
          AdminLibraryUpdate: {
            type: :object, description: 'An omitted or null field keeps its current value.',
            properties: { name: { type: :string }, writable: { type: :boolean, description: 'Ignored for a managed library' } }
          },
          AdminSettings: {
            type: :object, required: %w[ ai_identification write_corrections reading_assistant reading_assistant_cloud reading_assistant_available transcription transcription_available ai_backend identification_sources automatic_identification public_url wiktionary_lookup external_library_roots dictionaries ],
            properties: {
              ai_identification: { type: :boolean }, write_corrections: { type: :boolean, description: 'Write metadata corrections into the book files' },
              reading_assistant: { type: :boolean, description: 'Sends the text a reader has already read to the AI backend' },
              reading_assistant_cloud: { type: :boolean, description: 'Confirmation that book text may leave the server. While it is false, nothing is sent to a cloud backend (`claude`).' },
              reading_assistant_available: { type: :boolean, description: 'False: no feature of this version uses it, or no backend is configured. It cannot be turned on.' },
              transcription: { type: :boolean, description: 'The audio of audiobooks may be sent to the transcription server configured now. False again when its address changes' },
              transcription_available: { type: :boolean, description: 'False: no transcription server is configured. It cannot be turned on.' },
              ai_backend: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/AiBackend' } ], description: 'Configured on the server. Null: AI identification cannot be turned on.' },
              identification_sources: { type: :array, items: { type: :string, enum: %w[ isbn_text isbn_barcode ocr cover_match open_library google_books bnf ai ] },
                                        description: 'What can identify a book on this server' },
              automatic_identification: { type: :boolean, description: 'Used after each import; otherwise only when an admin asks' },
              public_url: { type: :string, nullable: true, description: 'Public address configured on the server' },
              wiktionary_lookup: { type: :boolean, description: 'Words that no dictionary of the server knows are sent to Wiktionary' },
              external_library_roots: { type: :array, items: { type: :string }, description: 'Folders of the server where an external library can be created, themselves included. ' \
                                                                                              'Empty: none is mounted, only managed libraries can be created.' },
              dictionaries: { type: :array, items: { '$ref' => '#/components/schemas/AdminDictionary' }, description: 'StarDict files found in `storage/dictionaries`' },
              search_by_meaning: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/SearchByMeaning' } ],
                                   description: 'Null while it is off: it comes with the reading assistant, once an embedding model is configured on the server. Missing on an older server.' }
            }
          },
          SearchByMeaning: {
            type: :object, required: %w[ model done total problem ], description: 'How far search by meaning is. It is ready when `done` reaches `total`; books are read in the background, which can take hours.',
            properties: {
              model: { type: :string, description: 'Name of the embedding model' }, done: { type: :integer, description: 'Books read so far' }, total: { type: :integer },
              problem: { type: :string, nullable: true, example: 'unreachable', description: 'What keeps it waiting: `unknown_model` (the AI server does not have the model) or `unreachable`. It tries again by itself. New values may appear.' }
            }
          },
          AdminDictionary: {
            type: :object, required: %w[ name language words state error ],
            properties: {
              name: { type: :string }, language: { type: :string, nullable: true, description: 'Two-letter code. Null: used for every book' }, words: { type: :integer },
              state: { type: :string, enum: %w[ waiting ready unreadable ] },
              error: { type: :string, nullable: true, enum: [ 'missing_file', 'not_dictzip', 'damaged', 'too_large', nil ], description: 'Why it is unreadable' }
            }
          },
          AiBackend: { type: :string, enum: %w[ claude ollama ] },
          AdminSettingsUpdate: {
            type: :object, description: 'An omitted or null field keeps its current value.',
            properties: { ai_identification: { type: :boolean }, write_corrections: { type: :boolean }, reading_assistant: { type: :boolean },
                          reading_assistant_cloud: { type: :boolean, description: 'Must be true to turn the reading assistant on with a cloud backend; ignored, and kept false, otherwise' },
                          wiktionary_lookup: { type: :boolean },
                          transcription: { type: :boolean, description: 'Allow the audio of audiobooks to be sent to the transcription server configured now' } }
          },
          TrashEntry: {
            type: :object, required: %w[ id title book_id library_id path cover file_size removed_at removed_by ],
            properties: {
              id: { type: :integer, format: :int64 }, title: { type: :string },
              book_id: { type: :integer, format: :int64, nullable: true, description: 'Null when only the file was kept' },
              library_id: { type: :integer, format: :int64, nullable: true },
              path: { type: :string, description: 'Relative to the library, or the full path when `library_id` is null' },
              cover: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/BookCover' } ] }, file_size: { type: :integer, format: :int64 },
              removed_at: { type: :string, format: 'date-time' }, removed_by: { type: :string, nullable: true, description: 'Email address of the user' }
            }
          },
          TrashMeta: {
            type: :object, required: %w[ next_cursor per_page total_count total_size retention_days ],
            properties: {
              next_cursor: { type: :string, nullable: true, description: 'Null on the last page' }, per_page: { type: :integer },
              total_count: { type: :integer }, total_size: { type: :integer, format: :int64, description: 'Bytes' },
              retention_days: { type: :integer, description: 'Older entries are deleted for good' }
            }
          },
          TrashList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/TrashEntry' } }, meta: { '$ref' => '#/components/schemas/TrashMeta' } }
          },
          TrashRestoration: {
            type: :object, required: %w[ book_id path ],
            properties: {
              book_id: { type: :integer, format: :int64, nullable: true, description: 'Null when the book is created again by a scan of the library' },
              path: { type: :string, description: 'Relative to the library. It differs from the original path when that one was taken.' }
            }
          },
          Activity: {
            type: :object, required: %w[ attention available running waiting scheduled failed finished ],
            properties: {
              attention: { '$ref' => '#/components/schemas/ActivityAttention' },
              available: { type: :boolean, description: 'False when the server keeps no job queue: every list is then empty' },
              running: { type: :array, items: { '$ref' => '#/components/schemas/RunningJob' } },
              waiting: { type: :array, items: { '$ref' => '#/components/schemas/WaitingJobs' } },
              scheduled: { type: :array, items: { '$ref' => '#/components/schemas/ScheduledJob' } },
              failed: { type: :array, items: { '$ref' => '#/components/schemas/FailedJob' } },
              finished: { type: :array, items: { '$ref' => '#/components/schemas/FinishedJob' } }
            }
          },
          ActivityAttention: {
            type: :object, required: Attention::KINDS.map(&:to_s), description: 'What waits for an admin',
            properties: Attention::KINDS.to_h { |kind| [ kind, { type: :integer } ] }
          },
          QueuedJob: { type: :object, required: job.keys.map(&:to_s), properties: job },
          WaitingJobs: {
            type: :object, required: %w[ kind label count jobs ],
            properties: { kind: job[:kind], label: job[:label], count: { type: :integer, description: 'All the jobs of this kind, `jobs` holds the first ones' },
                          jobs: { type: :array, items: { '$ref' => '#/components/schemas/QueuedJob' } } }
          },
          RunningJob: {
            type: :object, required: [ *job.keys.map(&:to_s), 'started_at' ],
            properties: job.merge(started_at: { type: :string, format: 'date-time' })
          },
          ScheduledJob: {
            type: :object, required: [ *job.keys.map(&:to_s), 'wait_reason', 'scheduled_at' ],
            properties: job.merge(wait_reason: { type: :string, enum: %w[ cooling_down database_busy file_busy retrying later ] },
                                  scheduled_at: { type: :string, format: 'date-time' })
          },
          FailedJob: {
            type: :object, required: [ *job.keys.map(&:to_s), 'failure_reason', 'technical_error', 'failed_at' ],
            properties: job.merge(failure_reason: { type: :string, enum: %w[ database_busy unreachable missing_file permission unexpected ] },
                                  technical_error: { type: :string }, failed_at: { type: :string, format: 'date-time' })
          },
          FinishedJob: {
            type: :object, required: [ *job.keys.map(&:to_s), 'finished_at', 'duration' ],
            properties: job.merge(finished_at: { type: :string, format: 'date-time' },
                                  duration: { type: :number, format: :double, description: 'Seconds, waiting time included' })
          },
          # Same flat shape as Book for a record and its tombstone.
          Bookmark: {
            type: :object, required: %w[ id updated_at ],
            description: 'A bookmark, or the tombstone of a deleted one (`deleted: true`). A tombstone only has `id`, `deleted` and `updated_at`; ' \
                         'a bookmark has every field except `deleted`.',
            properties: {
              id: { type: :integer, format: :int64 },
              uuid: { type: :string, format: :uuid, nullable: true, description: 'Given by the client that created it; null when created on the web' },
              book_id: { type: :integer, format: :int64 }, locator: { '$ref' => '#/components/schemas/Locator' },
              label: { type: :string, maxLength: Bookmark::MAX_LABEL_LENGTH },
              created_at: { type: :string, format: 'date-time' }, updated_at: { type: :string, format: 'date-time' },
              deleted: { type: :boolean, description: 'Only present, and true, on a tombstone' }
            }
          },
          BookmarkCreate: {
            type: :object, required: %w[ book_id locator ],
            properties: {
              uuid: { type: :string, format: :uuid, nullable: true, description: 'Generated by the client, unique per user: makes the create safe to retry' },
              book_id: { type: :integer, format: :int64 }, locator: { '$ref' => '#/components/schemas/Locator' },
              label: { type: :string, maxLength: Bookmark::MAX_LABEL_LENGTH, nullable: true, description: 'Default: the chapter title, the page or the percentage' },
              created_at: { type: :string, format: 'date-time', nullable: true, description: 'When it was made, for one sent later. Default: now. Never in the future.' }
            }
          },
          BookmarkUpdate: {
            type: :object, required: %w[ label ],
            properties: { label: { type: :string, maxLength: Bookmark::MAX_LABEL_LENGTH, description: 'An empty label restores the default one' } }
          },
          BookmarkList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/Bookmark' } }, meta: { '$ref' => '#/components/schemas/SyncMeta' } }
          },
          HighlightColor: { type: :string, enum: Annotation.colors.keys },
          Highlight: {
            type: :object, required: %w[ id updated_at ],
            description: 'A highlight with an optional note, or the tombstone of a deleted one (`deleted: true`). A tombstone only has `id`, `deleted` ' \
                         'and `updated_at`; a highlight has every field except `deleted`.',
            properties: {
              id: { type: :integer, format: :int64 },
              uuid: { type: :string, format: :uuid, nullable: true, description: 'Given by the client that created it; null when created on the web' },
              book_id: { type: :integer, format: :int64 }, locator: { '$ref' => '#/components/schemas/Locator' },
              text: { type: :string, description: 'The highlighted text' }, color: { '$ref' => '#/components/schemas/HighlightColor' },
              note: { type: :string, nullable: true },
              shared: { type: :boolean, description: 'Whether other readers can see the note, once they have read past it' },
              created_at: { type: :string, format: 'date-time' }, updated_at: { type: :string, format: 'date-time' },
              deleted: { type: :boolean, description: 'Only present, and true, on a tombstone' }
            }
          },
          HighlightCreate: {
            type: :object, required: %w[ book_id locator text ],
            properties: {
              uuid: { type: :string, format: :uuid, nullable: true, description: 'Generated by the client, unique per user: makes the create safe to retry' },
              book_id: { type: :integer, format: :int64 },
              locator: { description: 'With `href` and `locations.progression`, or a CFI range in `locations.cfi`; 32 KB at most. The highlight is found by ' \
                                      '`text` in every reader: send `text.highlight` with `before` and `after`, best as the text of the document itself ' \
                                      '(DOM `Range.toString()`), not cleaned.', allOf: [ { '$ref' => '#/components/schemas/Locator' } ] },
              text: { type: :string, description: "The highlighted text, cut after #{Annotation::MAX_TEXT_LENGTH} characters" },
              color: { description: 'Default: yellow', allOf: [ { '$ref' => '#/components/schemas/HighlightColor' } ] },
              note: { type: :string, maxLength: Annotation::MAX_NOTE_LENGTH, nullable: true },
              created_at: { type: :string, format: 'date-time', nullable: true, description: 'When it was made, for one sent later. Default: now. Never in the future.' }
            }
          },
          HighlightUpdate: {
            type: :object, description: 'An omitted or null field keeps its current value.',
            properties: { color: { '$ref' => '#/components/schemas/HighlightColor' },
                          note: { type: :string, maxLength: Annotation::MAX_NOTE_LENGTH, description: 'An empty note removes it, and stops sharing it' },
                          shared: { type: :boolean, description: 'Shares the note with the other readers, or withdraws it. Needs a note, and a name in the account. Send false with a text written while the note was private: another device may have shared it since.' } }
          },
          SharedNote: {
            type: :object, required: %w[ id author text note locator ],
            description: 'A note another reader shared, on a passage the user has read past.',
            properties: {
              id: { type: :string, description: 'Opaque. It changes when the author withdraws the note and shares it again.' }, author: { type: :string },
              text: { type: :string, description: 'The passage' }, note: { type: :string }, locator: { '$ref' => '#/components/schemas/Locator' }
            }
          },
          SharedNoteList: {
            type: :object, required: %w[ data ], properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/SharedNote' } } }
          },
          StoppingPoint: {
            type: :object, required: %w[ percentage title ],
            properties: { percentage: { type: :number, format: :double, minimum: 0, maximum: 1 },
                          title: { type: :string, nullable: true, description: 'Title of the chapter that ends there; null for a share of the book' } }
          },
          StoppingPointList: {
            type: :object, required: %w[ data page_count ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/StoppingPoint' } },
                          page_count: { type: :integer, nullable: true, description: 'For a PDF or a comic: any page from 1 to this one can be a stopping point' } }
          },
          SharedGoal: {
            type: :object, required: %w[ id book_id percentage page title started_by mine status members ],
            properties: {
              id: { type: :integer, format: :int64 }, book_id: { type: :integer, format: :int64 },
              percentage: { type: :number, format: :double, minimum: 0, maximum: 1 }, page: { type: :integer, nullable: true },
              title: { type: :string, nullable: true, description: 'Title of the last chapter to read. Null until the user got there, unless they chose it: a title can tell the story.' },
              started_by: { type: :string }, mine: { type: :boolean, description: 'Whether the user started it' },
              status: { type: :string, enum: %w[ invited joined declined ] },
              members: { type: :array, items: { '$ref' => '#/components/schemas/SharedGoalMember' }, description: 'Empty until the user joins' }
            }
          },
          SharedGoalMember: {
            type: :object, required: %w[ user_id name me reached ],
            properties: { user_id: { type: :integer, format: :int64 }, name: { type: :string }, me: { type: :boolean },
                          reached: { type: :boolean, description: 'Whether they got to the stopping point. It stays true when they go back.' } }
          },
          SharedGoalList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/SharedGoal' } }, meta: { '$ref' => '#/components/schemas/PageMeta' } }
          },
          SharedGoalCreate: {
            type: :object, required: %w[ book_id ], description: 'With `page` for a PDF or a comic, else with `percentage`: one of `listStoppingPoints`, or any place.',
            properties: { book_id: { type: :integer, format: :int64 }, percentage: { type: :number, format: :double, minimum: 0, maximum: 1 }, page: { type: :integer, minimum: 1 } }
          },
          HighlightList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/Highlight' } }, meta: { '$ref' => '#/components/schemas/SyncMeta' } }
          },
          HighlightPage: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/Highlight' } }, meta: { '$ref' => '#/components/schemas/PageMeta' } }
          },
          ReturningHighlights: {
            type: :object, required: %w[ data ],
            properties: { data: { type: :array, maxItems: HighlightReturn::PER_DAY, items: { '$ref' => '#/components/schemas/Highlight' } } }
          },
          HighlightReturn: {
            type: :object, required: %w[ highlight_id due_on dismissed ], description: 'What happens next to a highlight that came back.',
            properties: {
              highlight_id: { type: :integer, format: :int64 },
              due_on: { type: :string, format: :date, nullable: true, description: 'The day from which it can come back; null without an answer' },
              dismissed: { type: :boolean, description: 'It does not come back any more' }
            }
          },
          ReadStatusValue: { type: :string, enum: ReadStatus.statuses.keys },
          ReadStatus: {
            type: :object, required: %w[ book_id updated_at ],
            description: 'The read status of a book, or the tombstone of a cleared one (`deleted: true`). A tombstone only has `book_id`, `deleted` and ' \
                         '`updated_at`; a read status has every field except `deleted`.',
            properties: {
              book_id: { type: :integer, format: :int64 }, status: { '$ref' => '#/components/schemas/ReadStatusValue' },
              source: { type: :string, enum: ReadStatus.sources.keys, description: '`manual` when the user chose the status, `automatic` when reading progress set it' },
              finished_at: { type: :string, format: 'date-time', nullable: true, description: 'Set while the status is `read`' },
              updated_at: { type: :string, format: 'date-time' },
              deleted: { type: :boolean, description: 'Only present, and true, on a tombstone' }
            }
          },
          ReadStatusUpdate: {
            type: :object, required: %w[ status ],
            properties: { status: { '$ref' => '#/components/schemas/ReadStatusValue' },
                          chosen_at: { type: :string, format: 'date-time', nullable: true,
                                       description: 'When the user chose the status, for a choice sent later. Default: now. Never in the future, nor before the book arrived. ' \
                                                    'An older choice than the stored one does not replace it. `finished_at` follows it.' } }
          },
          ReadStatusList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/ReadStatus' } }, meta: { '$ref' => '#/components/schemas/SyncMeta' } }
          },
          Collection: {
            type: :object, required: %w[ id updated_at ],
            description: 'A collection, or the tombstone of a deleted one (`deleted: true`). A tombstone only has `id`, `deleted` and `updated_at`; ' \
                         'a collection has every field except `deleted`.',
            properties: {
              id: { type: :integer, format: :int64 },
              uuid: { type: :string, format: :uuid, nullable: true, description: 'Given by the client that created it; null when created on the web' },
              name: { type: :string, maxLength: 100 }, description: { type: :string, nullable: true },
              book_ids: { type: :array, items: { type: :integer, format: :int64 }, description: 'In the order they were added, oldest first. Can hold removed books: they come back when the book is restored.' },
              created_at: { type: :string, format: 'date-time' },
              updated_at: { type: :string, format: 'date-time', description: 'Also changes when its books do' },
              deleted: { type: :boolean, description: 'Only present, and true, on a tombstone' }
            }
          },
          CollectionCreate: {
            type: :object, required: %w[ name ],
            properties: {
              uuid: { type: :string, format: :uuid, nullable: true, description: 'Generated by the client, unique per user: makes the create safe to retry' },
              name: { type: :string, maxLength: 100, description: 'Unique per user, ignoring case' }, description: { type: :string, nullable: true }
            }
          },
          CollectionUpdate: {
            type: :object, description: 'An omitted or null field keeps its current value. Between two devices, the last request wins.',
            properties: { name: { type: :string, maxLength: 100, description: 'Unique per user, ignoring case' },
                          description: { type: :string, description: 'An empty description removes it' } }
          },
          CollectionList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/Collection' } }, meta: { '$ref' => '#/components/schemas/SyncMeta' } }
          },
          ReadingList: {
            type: :object, required: %w[ id updated_at ],
            description: 'A reading list, or the tombstone of a deleted one (`deleted: true`). A tombstone only has `id`, `deleted` and `updated_at`; ' \
                         'a reading list has every field except `deleted`.',
            properties: {
              id: { type: :integer, format: :int64 },
              uuid: { type: :string, format: :uuid, nullable: true, description: 'Given by the client that created it; null when created on the web' },
              name: { type: :string, maxLength: 100 }, description: { type: :string, nullable: true },
              book_ids: { type: :array, items: { type: :integer, format: :int64 }, description: 'In reading order. Can hold removed books: they come back when the book is restored.' },
              created_at: { type: :string, format: 'date-time' },
              updated_at: { type: :string, format: 'date-time', description: 'Also changes when its books do' },
              deleted: { type: :boolean, description: 'Only present, and true, on a tombstone' }
            }
          },
          ReadingListCreate: {
            type: :object, required: %w[ name ],
            properties: {
              uuid: { type: :string, format: :uuid, nullable: true, description: 'Generated by the client, unique per user: makes the create safe to retry' },
              name: { type: :string, maxLength: 100, description: 'Unique per user, ignoring case' }, description: { type: :string, nullable: true }
            }
          },
          ReadingListUpdate: {
            type: :object, description: 'An omitted or null field keeps its current value. Between two devices, the last request wins.',
            properties: { name: { type: :string, maxLength: 100, description: 'Unique per user, ignoring case' },
                          description: { type: :string, description: 'An empty description removes it' } }
          },
          ReadingListList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/ReadingList' } }, meta: { '$ref' => '#/components/schemas/SyncMeta' } }
          },
          ReadingListBookUpdate: {
            type: :object,
            properties: { position: { type: :integer, nullable: true, description: '1 is the first; clamped to the list. Null: a new book goes last, a book already there stays' } }
          },
          BookDictionaries: {
            type: :object, required: %w[ dictionaries wiktionary ],
            properties: {
              dictionaries: { type: :array, items: { '$ref' => '#/components/schemas/Dictionary' } },
              wiktionary: { type: :boolean, description: 'Words that no dictionary knows are looked up on Wiktionary: tell the user that the word leaves the server' }
            }
          },
          Dictionary: {
            type: :object, required: %w[ name language words ],
            properties: { name: { type: :string }, language: { type: :string, nullable: true, description: 'Two-letter code. Null: used for every book' }, words: { type: :integer } }
          },
          DefinitionList: {
            type: :object, required: %w[ word definitions wiktionary_unavailable ],
            properties: {
              word: { type: :string, description: 'The word that was looked up, without the punctuation around it' },
              definitions: { type: :array, items: { '$ref' => '#/components/schemas/Definition' }, description: 'Empty: no entry' },
              wiktionary_unavailable: { type: :boolean, description: 'No dictionary knows the word and Wiktionary did not answer: worth another try later' }
            }
          },
          Definition: {
            type: :object, required: %w[ headword html source url ],
            properties: {
              headword: { type: :string, description: 'The entry that was found: `study` for `studies`' },
              html: { type: :string, description: 'Text with simple formatting only: no link, image, style or script' },
              source: { type: :string, description: 'Name of the dictionary, or `Wiktionary`' },
              url: { type: :string, nullable: true, description: 'Page of the entry on Wiktionary, to credit and link (CC BY-SA 4.0). Null for a dictionary of the server' }
            }
          },
          ReaderFont: { type: :string, enum: User::READER_FONTS },
          ReaderTheme: { type: :string, enum: User::READER_THEMES },
          ReaderMargins: { type: :string, enum: User::READER_MARGINS },
          ComicDirection: { type: :string, enum: ComicSetting::DIRECTIONS, description: 'Side the next page comes from: `ltr` right, `rtl` left' },
          ComicLayout: { type: :string, enum: ComicSetting::LAYOUTS, description: '`single` one page, `double` two facing pages, `scroll` one strip without gaps' },
          ReaderSettings: { type: :object, required: %w[ font font_size theme margins ], properties: reader_settings },
          Tonight: {
            type: :object, required: %w[ suggestion refused ],
            properties: {
              suggestion: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/TonightSuggestion' } ], description: 'Null when nothing is left to suggest today, or when there is no book to read' },
              refused: { type: :boolean, description: 'True while books refused today are kept away: `bringBackTonightBooks` undoes it' }
            }
          },
          TonightSuggestion: {
            type: :object, required: %w[ book reason ],
            properties: { book: { '$ref' => '#/components/schemas/Book' }, reason: { '$ref' => '#/components/schemas/TonightReason' } }
          },
          TonightReason: {
            type: :object, required: %w[ code text ], description: 'Why this book: a fact from the reading data of the user.',
            properties: {
              code: { type: :string, example: 'next_in_series', description: 'Stable name. New ones may appear.' },
              text: { type: :string, example: 'Next in Sherlock Holmes. You finished The Memoirs 2 days ago.', description: 'For people, in the language of the account' }
            }
          },
          TonightFit: {
            type: :object, required: %w[ book kind text count minutes measured ],
            properties: {
              book: { '$ref' => '#/components/schemas/Book' },
              kind: { type: :string, example: 'chapter', description: '`book` (all of it), `rest` (to its end), `chapter` (to the end of the current one), `chapters` or `pages` (`count` of them). New kinds may appear.' },
              text: { type: :string, example: 'To the end of your chapter', description: 'For people, in the language of the account' },
              count: { type: :integer, minimum: 1 },
              minutes: { type: :integer, minimum: 1, description: 'Estimated reading time, never more than the time given' },
              measured: { type: :boolean, description: "True when `minutes` follows the pace measured on the user's own reading, false for an average pace" }
            }
          },
          TonightFits: { type: :object, required: %w[ data ], properties: { data: { type: :array, maxItems: Tonight::Fits::SIZE, items: { '$ref' => '#/components/schemas/TonightFit' } } } },
          TonightRefusal: {
            type: :object, required: %w[ book_id ],
            properties: {
              book_id: { type: :integer, format: :int64 },
              time_zone: { type: :string, nullable: true, example: 'Europe/Paris', description: 'IANA name of the time zone of the device, which says when today ends. Without it the book stays away for 24 hours.' }
            }
          },
          ReadingTime: {
            type: :object, required: %w[ book_id minutes measured ],
            properties: {
              book_id: { type: :integer, format: :int64 },
              minutes: { type: :integer, minimum: 1, nullable: true, description: 'For the whole book; null when its length is not known. Multiply by a share of the book for the time left in a chapter.' },
              measured: { type: :boolean, description: "True when `minutes` follows the pace measured on the user's own reading, false for an average pace" }
            }
          },
          ComicSettings: { type: :object, required: %w[ direction layout standalone_pages ], properties: comic_settings },
          ComicSettingsUpdate: { type: :object, description: 'An omitted or null field keeps its current value.', properties: comic_settings },
          ReaderSettingsUpdate: { type: :object, description: 'An omitted or null field keeps its current value.', properties: reader_settings }
        },
        securitySchemes: {
          bearer: { type: :http, scheme: :bearer, description: 'API token returned by a sign-in, or created on the account page' }
        }
      },
      servers: [
        {
          url: 'https://{defaultHost}',
          variables: {
            defaultHost: {
              default: ENV.fetch('SNUGREAD_HOST', 'localhost:3000')
            }
          }
        }
      ]
    }
  }

  # Specify the format of the output Swagger file when running 'rswag:specs:swaggerize'.
  # The openapi_specs configuration option has the filename including format in
  # the key, this may want to be changed to avoid putting yaml in json files.
  # Defaults to json. Accepts ':json' and ':yaml'.
  config.openapi_format = :yaml
end

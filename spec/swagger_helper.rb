# frozen_string_literal: true

require 'rails_helper'

reader_settings = {
  font: { '$ref' => '#/components/schemas/ReaderFont' },
  font_size: { type: :integer, minimum: User::READER_FONT_SIZES.min, maximum: User::READER_FONT_SIZES.max, description: 'Percent of the default size' },
  theme: { '$ref' => '#/components/schemas/ReaderTheme' },
  margins: { '$ref' => '#/components/schemas/ReaderMargins' }
}

job = {
  id: { type: :integer, format: :int64 }, kind: { type: :string, description: 'Stable name, such as `library_scan_job`. New kinds may appear.' },
  label: { type: :string, description: 'What the job does, in the language of the account' },
  book_id: { type: :integer, format: :int64, nullable: true }, library_id: { type: :integer, format: :int64, nullable: true, description: 'Only for a job about a whole library' },
  subject_name: { type: :string, nullable: true, description: 'Title of the book or name of the library' }
}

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
              code: { type: :string, example: 'not_found' }, message: { type: :string, example: 'Book not found' },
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
                          server_time: { type: :string, format: 'date-time' } }
          },
          User: {
            type: :object, required: %w[ id email_address role locale automatic_locale ],
            properties: {
              id: { type: :integer, format: :int64 }, email_address: { type: :string }, role: { type: :string, enum: User.roles.keys },
              locale: { type: :string, description: 'Language of the emails and of the labels sent by the server' },
              automatic_locale: { type: :boolean, description: 'True when the user never chose a language: `locale` is then the default one' }
            }
          },
          AccountUpdate: {
            type: :object, description: 'An omitted or null field keeps its current value.',
            properties: { locale: { type: :string, enum: [ 'auto', *I18n.available_locales.map(&:to_s) ], description: '`auto` clears the choice' } }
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
          Library: {
            type: :object, required: %w[ id name slug kind ],
            properties: { id: { type: :integer, format: :int64 }, name: { type: :string }, slug: { type: :string }, kind: { type: :string, enum: Library.kinds.keys } }
          },
          LibraryList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/Library' } }, meta: { '$ref' => '#/components/schemas/PageMeta' } }
          },
          # One flat schema for a book and its tombstone: a oneOf makes the Kotlin generator merge both branches with every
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
              format: { type: :string, enum: Book.formats.keys }, file_size: { type: :integer, format: :int64 }, checksum: { type: :string, description: 'SHA-256 of the file' },
              page_count: { type: :integer, nullable: true }, word_count: { type: :integer, nullable: true },
              cover: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/BookCover' } ] },
              download_url: { type: :string }, created_at: { type: :string, format: 'date-time' }, updated_at: { type: :string, format: 'date-time' },
              deleted: { type: :boolean, description: 'Only present, and true, on a tombstone' },
              removed_at: { type: :string, format: 'date-time', description: 'Only present on a tombstone' }
            }
          },
          BookAuthor: {
            type: :object, required: %w[ id name role ],
            properties: { id: { type: :integer, format: :int64 }, name: { type: :string }, role: { type: :string, description: 'Free text, usually `author`' } }
          },
          BookSeries: {
            type: :object, required: %w[ id name position ],
            properties: { id: { type: :integer, format: :int64 }, name: { type: :string }, position: { type: :number, format: :double, nullable: true } }
          },
          BookCover: {
            type: :object, required: %w[ full_url thumb_url ],
            properties: { full_url: { type: :string }, thumb_url: { type: :string } }
          },
          BookList: {
            type: :object, required: %w[ data meta ],
            properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/Book' } }, meta: { '$ref' => '#/components/schemas/SyncMeta' } }
          },
          Locator: {
            type: :object, description: 'Readium Locator; `href` or `locations` is required, 10 KB at most. See docs/decisions/0001-web-reader.md',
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
            properties: { before: { type: :string, nullable: true }, highlight: { type: :string, nullable: true }, after: { type: :string, nullable: true } }
          },
          Progress: {
            type: :object, required: %w[ book_id locator percentage device_name updated_at ],
            properties: {
              book_id: { type: :integer, format: :int64 }, locator: { '$ref' => '#/components/schemas/Locator' },
              percentage: { type: :number, format: :double, minimum: 0, maximum: 1 }, device_name: { type: :string, nullable: true },
              updated_at: { type: :string, format: 'date-time', description: 'ISO 8601 with milliseconds' }
            }
          },
          ProgressUpdate: {
            type: :object, required: %w[ locator percentage ],
            properties: { locator: { '$ref' => '#/components/schemas/Locator' }, percentage: { type: :number, format: :double, minimum: 0, maximum: 1 },
                          device_name: { type: :string, maxLength: 100, nullable: true } }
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
            type: :object, required: %w[ ai_identification write_corrections ai_backend public_url ],
            properties: {
              ai_identification: { type: :boolean }, write_corrections: { type: :boolean, description: 'Write metadata corrections into the book files' },
              ai_backend: { nullable: true, allOf: [ { '$ref' => '#/components/schemas/AiBackend' } ], description: 'Configured on the server. Null: AI identification cannot be turned on.' },
              public_url: { type: :string, nullable: true, description: 'Public address configured on the server' }
            }
          },
          AiBackend: { type: :string, enum: %w[ claude ollama ] },
          AdminSettingsUpdate: {
            type: :object, description: 'An omitted or null field keeps its current value.',
            properties: { ai_identification: { type: :boolean }, write_corrections: { type: :boolean } }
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
          ReaderFont: { type: :string, enum: User::READER_FONTS },
          ReaderTheme: { type: :string, enum: User::READER_THEMES },
          ReaderMargins: { type: :string, enum: User::READER_MARGINS },
          ReaderSettings: { type: :object, required: %w[ font font_size theme margins ], properties: reader_settings },
          ReaderSettingsUpdate: { type: :object, description: 'An omitted or null field keeps its current value.', properties: reader_settings }
        },
        securitySchemes: {
          bearer: { type: :http, scheme: :bearer, description: 'Personal API token created on the account page' }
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

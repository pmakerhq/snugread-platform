# frozen_string_literal: true

require 'rails_helper'

reader_settings = {
  font: { '$ref' => '#/components/schemas/ReaderFont' },
  font_size: { type: :integer, minimum: User::READER_FONT_SIZES.min, maximum: User::READER_FONT_SIZES.max, description: 'Percent of the default size' },
  theme: { '$ref' => '#/components/schemas/ReaderTheme' },
  margins: { '$ref' => '#/components/schemas/ReaderMargins' }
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
            type: :object, required: %w[ id email_address role locale ],
            properties: { id: { type: :integer, format: :int64 }, email_address: { type: :string }, role: { type: :string, enum: User.roles.keys }, locale: { type: :string } }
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
              locked_fields: { type: :array, items: { '$ref' => '#/components/schemas/BookMetadataField' }, description: 'Edited by hand: never replaced by a scan or a lookup' },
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
              subjects: { type: :array, nullable: true, items: { type: :string }, description: 'The whole list; a comma separates two subjects' },
              unlock: { type: :array, nullable: true, items: { '$ref' => '#/components/schemas/BookMetadataField' }, description: 'Fields scans and lookups may update again; their values are kept' }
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
            type: :object, required: %w[ id book relative_path writable reason detail repairable analyzed_at ],
            properties: { id: { type: :integer, format: :int64, description: 'The id of the book' } }.merge(book_file,
              reason: { type: :string, nullable: true }, detail: { type: :string, nullable: true, description: 'Technical detail, when the reason is a generic one' },
              repairable: { type: :boolean, description: 'A damaged PDF that can be repaired' }, analyzed_at: { type: :string, format: 'date-time', nullable: true })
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
              collection_id: { type: :integer, format: :int64, nullable: true, description: 'For `add_to_collection`: one of the user\'s own collections' }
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

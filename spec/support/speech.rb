# A browser with voices (speech_stub.js): the Chromium of the specs has none.
module SpeechHelpers
  def with_voices(script = "")
    page.driver.with_playwright_page { _1.context.add_init_script(script: Rails.root.join("spec/support/speech_stub.js").read + script) }
  end

  def spoken(key = "text") = page.evaluate_script("speech.spoken.map(said => said.#{key})")

  # Waits for the sentence.
  def hear(text)
    page.document.synchronize do
      current = page.evaluate_script("speech.current?.text")
      raise Capybara::ExpectationNotMet, "hears #{current.inspect} after #{spoken.last(3).inspect}" unless current == text
    end
  end

  # Waits for the voice to go on.
  def end_sentence(count = 1)
    count.times do
      said = spoken.size
      page.execute_script("speech.end()")
      page.document.synchronize { raise Capybara::ExpectationNotMet, "nothing after #{spoken.last.inspect}" unless spoken.size > said }
    end
  end
end

RSpec.configure { |config| config.include SpeechHelpers, type: :system }

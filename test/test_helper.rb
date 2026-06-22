ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Give each parallel worker its own Mongo database so concurrent
    # Mongoid.purge! calls in one worker don't wipe another worker's data.
    parallelize_setup do |worker|
      config = Mongoid.clients[:default]
      Mongoid::Config.override_database("#{config[:database]}_#{worker}")
    end

    # Add more helper methods to be used by all tests here...

    # Clean up MongoDB before each test
    setup do
      Mongoid.purge!
    end
  end
end

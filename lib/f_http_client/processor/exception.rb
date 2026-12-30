# frozen_string_literal: true

module FHTTPClient
  module Processor
    # This Service proccess a HTTP exception generating failure result.
    #
    # Example:
    #
    # def process
    #   error = Errno::ECONNREFUSED.new('Failed to open TCP connection to :80')
    #   FHTTPClient::Processor::ResponseProcessor.(error: error)
    #     .on_failure(:connection_refused) {  return 'The server has been refused the connection.' }
    #     .on_failure { |error_message| return "Generic #{error_message}" }
    # end
    #
    # proccess
    # # => 'The server has been refused the connection.'
    class Exception < FHTTPClient::Service
      CONNECTION_ERRORS = [
        SocketError,
        Errno::ECONNRESET,
        Errno::EHOSTUNREACH,
        Errno::ENETUNREACH,
        Errno::EPIPE,
        EOFError,
        Net::ProtocolError,
        Net::HTTPBadResponse,
        Net::HTTPHeaderSyntaxError
      ].freeze

      option :error
      option :log_strategy, default: -> { :null }

      def run
        log_data.and_then { Failure(error_name, :exception, data: error) }
      end

      private

      def error_name
        case error
        when Errno::ECONNREFUSED
          :connection_refused
        when *CONNECTION_ERRORS
          :connection_error
        when OpenSSL::SSL::SSLError
          :ssl_error
        when JSON::ParserError
          :parse_error
        when HTTParty::RedirectionTooDeep
          :too_many_redirects
        when Errno::ETIMEDOUT, ->(err) { err.class.to_s.match?(/timeout/i) }
          :timeout
        else
          :uncaught_error
        end
      end

      def log_data
        FHTTPClient::Log.(
          message: {
            error: error.class.to_s,
            message: error.message,
            backtrace: Array(error.backtrace).join(', ')
          }.to_json,
          tags: 'EXTERNAL REQUEST',
          level: :error,
          strategy: log_strategy
        )
      end
    end
  end
end

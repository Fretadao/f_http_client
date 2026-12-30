# frozen_string_literal: true

RSpec.describe FHTTPClient::Base do
  describe 'not implemented methods' do
    describe '#path_template' do
      subject(:client) do
        Class.new(described_class) do
          base_uri 'localhost:3000'

          def make_request
            self.class.get(formatted_path)
          end
        end
      end

      it { expect { client.() }.to raise_error NotImplementedError, 'Clients must implement #path_template' }
    end

    describe '#make_request' do
      subject(:client) do
        Class.new(described_class) do
          base_uri 'localhost:3000'

          def self.config
            FHTTPClient::Configuration.config
          end

          def path_template
            '/users/'
          end
        end
      end

      it { expect { client.() }.to raise_error NotImplementedError, 'Clients must implement #make_request' }
    end

    describe '.config' do
      subject(:client) { Class.new(described_class) }

      it { expect { client.config }.to raise_error NotImplementedError, 'Clients must implement .config' }
    end
  end

  describe '.parser' do
    it { expect(described_class.parser).to eq(FHTTPClient::Parser::Response) }
  end

  describe '.base_uri' do
    context 'when client provides a base_uri' do
      subject(:client) do
        Class.new(described_class) do
          base_uri 'https://blog.com'
        end
      end

      it 'uses client base_uri' do
        expect(client.base_uri).to eq('https://blog.com')
      end
    end
  end

  describe '.cache_strategy' do
    context 'when a nil cache_strategy is informed' do
      subject(:client) do
        Class.new(described_class) do
          def self.config
            FHTTPClient::Configuration.config
          end

          cache_strategy nil
        end
      end

      it 'keeps the default cache_strategy' do
        expect(client.cache_strategy).to eq(:null)
      end
    end

    context 'when a blank cache_strategy is informed' do
      subject(:client) do
        Class.new(described_class) do
          def self.config
            FHTTPClient::Configuration.config
          end

          cache_strategy ''
        end
      end

      it 'changes to an empty value' do
        expect(client.cache_strategy).to eq('')
      end
    end

    context 'when a cache_strategy is informed' do
      subject(:client) do
        Class.new(described_class) do
          def self.config
            FHTTPClient::Configuration.config
          end

          cache_strategy :rails
        end
      end

      it 'changes to the new value' do
        expect(client.cache_strategy).to eq(:rails)
      end
    end
  end

  describe '.cache_expires_in' do
    context 'when a nil cache_expires_in is informed' do
      subject(:client) do
        Class.new(described_class) do
          def self.config
            FHTTPClient::Configuration.config
          end

          cache_expires_in nil
        end
      end

      it 'keeps the default cache_expires_in' do
        expect(client.cache_expires_in).to be_zero
      end
    end

    context 'when a blank cache_expires_in is informed' do
      subject(:client) do
        Class.new(described_class) do
          def self.config
            FHTTPClient::Configuration.config
          end

          cache_expires_in ''
        end
      end

      it 'changes to an empty value' do
        expect(client.cache_expires_in).to eq('')
      end
    end

    context 'when a cache_expires_in is informed' do
      subject(:client) do
        Class.new(described_class) do
          def self.config
            FHTTPClient::Configuration.config
          end

          cache_expires_in 3_600
        end
      end

      it 'changes to the new value' do
        expect(client.cache_expires_in).to eq(3_600)
      end
    end
  end

  describe '.open_timeout and .read_timeout' do
    context 'when not overridden on the client class' do
      subject(:client) do
        Class.new(described_class) do
          def self.config
            FHTTPClient::Configuration.config
          end
        end
      end

      it 'uses default timeouts from configuration', :aggregate_failures do
        expect(client.open_timeout).to eq(5)
        expect(client.read_timeout).to eq(30)
      end
    end

    context 'when overridden on the client class before .config is defined' do
      subject(:client) do
        Class.new(described_class) do
          open_timeout 2
          read_timeout 10

          def self.config
            FHTTPClient::Configuration.config
          end
        end
      end

      it 'returns the overridden timeouts without calling .config at class load', :aggregate_failures do
        expect(client.open_timeout).to eq(2)
        expect(client.read_timeout).to eq(10)
      end
    end

    context 'when customized on FHTTPClient::Configuration' do
      subject(:client) do
        Class.new(described_class) do
          def self.config
            FHTTPClient::Configuration.config
          end
        end
      end

      before do
        FHTTPClient::Configuration.configure do |config|
          config.open_timeout = 8
          config.read_timeout = 45
        end
      end

      it 'reads the configured timeouts dynamically', :aggregate_failures do
        expect(client.open_timeout).to eq(8)
        expect(client.read_timeout).to eq(45)
      end
    end
  end

  describe '#run' do
    context 'when base_uri is not provided' do
      subject(:find_post) do
        Class.new(described_class) do
          def self.config
            FHTTPClient::Configuration.config
          end

          private

          def make_request
            self.class.get(formatted_path, headers: headers)
          end

          def path_template
            '/posts/%<id>s'
          end

          def headers
            {
              'Content-Type' => 'application/json'
            }.merge(@headers)
          end
        end
      end

      it { expect(find_post.()).to have_failed_with(:no_base_uri_configured) }
    end

    context 'when base_uri is provided from the configuration class' do
      subject(:find_post) do
        Class.new(described_class) do
          def self.config
            FHTTPClient::Configuration.config
          end

          private

          def make_request
            self.class.get(formatted_path, headers: headers)
          end

          def path_template
            '/posts/%<id>s'
          end

          def headers
            {
              'Content-Type' => 'application/json'
            }.merge(@headers)
          end
        end
      end

      before do
        FHTTPClient::Configuration.configure do |config|
          config.base_uri = 'https://api.myblog.com'
        end
      end

      context 'but path_params is not informed' do
        it { expect { find_post.() }.to raise_error(KeyError, 'key<id> not found') }
      end

      context 'and path_params is informed' do
        let(:post_id) { 25 }

        context 'but an unknow error happens' do
          before do
            stub_get_error(to: "https://api.myblog.com/posts/#{post_id}", error: RuntimeError, message: 'strange error')
          end

          it { expect { find_post.(path_params: { id: post_id }) }.to raise_error(RuntimeError, 'strange error') }
        end

        context 'but the upstream returns malformed JSON' do
          before do
            allow_get_request(to: "https://api.myblog.com/posts/#{post_id}").to_return(
              status: 200,
              body: '<html>502 Bad Gateway</html>',
              headers: { 'Content-Type' => 'application/json' }
            )
          end

          it 'fails with parse_error and exception', :aggregate_failures do
            failed_call = find_post.(path_params: { id: post_id })
            expect(failed_call).to have_failed_with(:parse_error, :exception)
            expect(failed_call.error).to be_an_instance_of(JSON::ParserError)
          end
        end

        context 'and default timeouts are applied per request without mutating default_options' do
          before do
            stub_get(to: "https://api.myblog.com/posts/#{post_id}", response_status: 200, response_body: {})
          end

          it 'applies configured open_timeout and read_timeout to the HTTParty request', :aggregate_failures do
            response = find_post.(path_params: { id: post_id }).value

            expect(response.request.options[:open_timeout]).to eq(5)
            expect(response.request.options[:read_timeout]).to eq(30)
            expect(find_post.default_options[:open_timeout]).to be_nil
            expect(find_post.default_options[:read_timeout]).to be_nil
          end
        end

        context 'and the request passes a per-request timeout option' do
          subject(:per_request_timeout_post) do
            Class.new(described_class) do
              def self.config
                FHTTPClient::Configuration.config
              end

              private

              def make_request
                self.class.get(formatted_path, headers: headers, timeout: 120)
              end

              def path_template
                '/posts/%<id>s'
              end

              def headers
                { 'Content-Type' => 'application/json' }.merge(@headers)
              end
            end
          end

          before do
            stub_get(to: "https://api.myblog.com/posts/#{post_id}", response_status: 200, response_body: {})
          end

          it 'preserves the per-request timeout without injecting open_timeout or read_timeout', :aggregate_failures do
            response = per_request_timeout_post.(path_params: { id: post_id }).value

            expect(response.request.options[:timeout]).to eq(120)
            expect(response.request.options[:open_timeout]).to be_nil
            expect(response.request.options[:read_timeout]).to be_nil
          end
        end

        context 'and the subclass already configured default_timeout' do
          subject(:timed_post) do
            Class.new(described_class) do
              default_timeout 12

              def self.config
                FHTTPClient::Configuration.config
              end

              private

              def make_request
                self.class.get(formatted_path, headers: headers)
              end

              def path_template
                '/posts/%<id>s'
              end

              def headers
                { 'Content-Type' => 'application/json' }.merge(@headers)
              end
            end
          end

          before do
            stub_get(to: "https://api.myblog.com/posts/#{post_id}", response_status: 200, response_body: {})
          end

          it 'preserves default_timeout without injecting open_timeout or read_timeout', :aggregate_failures do
            response = timed_post.(path_params: { id: post_id }).value

            expect(response.request.options[:timeout]).to eq(12)
            expect(response.request.options[:open_timeout]).to be_nil
            expect(response.request.options[:read_timeout]).to be_nil
          end
        end

        context 'and the subclass partially overrides only open_timeout' do
          subject(:partial_timeout_post) do
            Class.new(described_class) do
              open_timeout 3

              def self.config
                FHTTPClient::Configuration.config
              end

              private

              def make_request
                self.class.get(formatted_path, headers: headers)
              end

              def path_template
                '/posts/%<id>s'
              end

              def headers
                { 'Content-Type' => 'application/json' }.merge(@headers)
              end
            end
          end

          before do
            stub_get(to: "https://api.myblog.com/posts/#{post_id}", response_status: 200, response_body: {})
          end

          it 'keeps the subclass open_timeout and falls back to configured read_timeout', :aggregate_failures do
            response = partial_timeout_post.(path_params: { id: post_id }).value

            expect(response.request.options[:open_timeout]).to eq(3)
            expect(response.request.options[:read_timeout]).to eq(30)
          end
        end

        context 'and the request passes explicit read_timeout' do
          subject(:explicit_read_timeout_post) do
            Class.new(described_class) do
              def self.config
                FHTTPClient::Configuration.config
              end

              private

              def make_request
                self.class.get(formatted_path, headers: headers, read_timeout: 15)
              end

              def path_template
                '/posts/%<id>s'
              end

              def headers
                { 'Content-Type' => 'application/json' }.merge(@headers)
              end
            end
          end

          before do
            stub_get(to: "https://api.myblog.com/posts/#{post_id}", response_status: 200, response_body: {})
          end

          it 'preserves explicit read_timeout and applies default open_timeout', :aggregate_failures do
            response = explicit_read_timeout_post.(path_params: { id: post_id }).value

            expect(response.request.options[:open_timeout]).to eq(5)
            expect(response.request.options[:read_timeout]).to eq(15)
          end
        end

        context 'but a connection exception happens' do
          before { stub_get_timeout(to: "https://api.myblog.com/posts/#{post_id}") }

          it 'fails with info about exception', :aggregate_failures do
            result = find_post.(path_params: { id: post_id })
            expect(result).to have_failed_with(:timeout, :exception)
            expect(result.error).to be_an_instance_of(Net::OpenTimeout)
          end
        end

        context 'and request receives a response' do
          before do
            stub_get(
              to: "https://api.myblog.com/posts/#{post_id}",
              response_status: response_status,
              response_body: response_body
            )
          end

          context 'but response is an HTTP error' do
            let(:response_status) { 404 }
            let(:response_body) { {} }

            it 'fails with not found', :aggregate_failures do
              processed_response = find_post.(path_params: { id: post_id })
              expect(processed_response).to have_failed_with(:not_found, :client_error)
              expect(processed_response.error).to be_an_instance_of(HTTParty::Response)
            end
          end
        end
      end
    end

    context 'when base_uri is provided in current service class' do
      subject(:find_post) do
        Class.new(described_class) do
          def self.config
            FHTTPClient::Configuration.config
          end

          base_uri 'https://api.myblog.com'

          private

          def make_request
            self.class.get(formatted_path, headers: headers)
          end

          def path_template
            '/posts/%<id>s'
          end

          def headers
            {
              'Content-Type' => 'application/json'
            }.merge(@headers)
          end
        end
      end

      context 'but path_params is not informed' do
        it { expect { find_post.() }.to raise_error(KeyError, 'key<id> not found') }
      end

      context 'and path_params is informed' do
        let(:post_id) { 25 }

        context 'but an unknow error happens' do
          before do
            stub_get_error(to: "https://api.myblog.com/posts/#{post_id}", error: RuntimeError, message: 'strange error')
          end

          it { expect { find_post.(path_params: { id: post_id }) }.to raise_error(RuntimeError, 'strange error') }
        end

        context 'but a connection exception happens' do
          before { stub_get_timeout(to: "https://api.myblog.com/posts/#{post_id}") }

          it 'fails with info about exception', :aggregate_failures do
            result = find_post.(path_params: { id: post_id })
            expect(result).to have_failed_with(:timeout, :exception)
            expect(result.error).to be_an_instance_of(Net::OpenTimeout)
          end
        end

        context 'and request receives a response' do
          before do
            stub_get(
              to: "https://api.myblog.com/posts/#{post_id}",
              response_status: response_status,
              response_body: response_body
            )
          end

          context 'but response is an HTTP error' do
            let(:response_status) { 404 }
            let(:response_body) { {} }

            it 'fails with not found', :aggregate_failures do
              processed_response = find_post.(path_params: { id: post_id })
              expect(processed_response).to have_failed_with(:not_found, :client_error)
              expect(processed_response.error).to be_an_instance_of(HTTParty::Response)
            end
          end
        end
      end
    end
  end
end

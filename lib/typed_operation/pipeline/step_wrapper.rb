# rbs_inline: enabled
# frozen_string_literal: true

module TypedOperation
  class Pipeline
    # Wraps a step operation to handle conditions and error attribution.
    class StepWrapper
      include Result::Mixin
      include CallableResolver

      # @rbs @operation: untyped
      # @rbs @name: Symbol
      # @rbs @condition: (^(untyped) -> bool)?
      # @rbs @failure_handler: (^(untyped, Symbol) -> untyped)?
      # @rbs @first_step: bool
      # @rbs @uses_kwargs: bool
      # @rbs @required_params: Array[Symbol]
      # @rbs @prefilled_params: Hash[Symbol, untyped]

      #: (untyped, name: Symbol, condition: (^(untyped) -> bool)?, failure_handler: (^(untyped, Symbol) -> untyped)?, ?first_step: bool) -> void
      def initialize(operation, name:, condition:, failure_handler:, first_step: false)
        @operation = operation
        @name = name
        @condition = condition
        @failure_handler = failure_handler
        @first_step = first_step
        @uses_kwargs = uses_kwargs?(operation)
        @required_params = extract_required_params(operation)
        @prefilled_params = extract_prefilled_params(operation)
      end

      #: (*untyped, **untyped) -> untyped
      def call(*args, **kwargs)
        if @first_step
          call_first_step(*args, **kwargs)
        else
          call_subsequent_step(args.first)
        end
      end

      private

      #: (*untyped, **untyped) -> untyped
      def call_first_step(*args, **kwargs)
        context = kwargs.any? ? kwargs : (args.first || {})

        if (condition = @condition) && !condition.call(context)
          return Success(context)
        end

        result = if args.empty? && kwargs.any?
          @operation.call(**kwargs)
        elsif args.any? && kwargs.empty?
          @operation.call(*args)
        elsif args.any? && kwargs.any?
          @operation.call(*args, **kwargs)
        else
          @operation.call
        end

        handle_failure(result)
      end

      #: (untyped) -> untyped
      def call_subsequent_step(input)
        context = normalize_input(input)

        if (condition = @condition) && !condition.call(context)
          return Success(context)
        end

        result = if @uses_kwargs && context.is_a?(Hash)
          extracted = extract_from_context(context, @required_params)
          @operation.call(**extracted.merge(@prefilled_params))
        else
          @operation.call(context)
        end
        handle_failure(result)
      end

      #: (untyped) -> untyped
      def handle_failure(result)
        if result.failure? && @failure_handler
          handled = @failure_handler.call(Result.wrap(result).error, @name)
          return handled if result?(handled)
        end
        result
      end

      #: (untyped) -> bool
      def result?(value)
        value.respond_to?(:success?) && value.respond_to?(:failure?)
      end

      #: (untyped) -> untyped
      def normalize_input(input)
        case input
        when Hash then input
        when nil then {}
        else input
        end
      end
    end
  end
end

# Stage 1: Builder
FROM ubuntu:latest AS builder

WORKDIR /app

# Create two files in builder stage
RUN echo "Multistage build is successful" > message.txt
RUN echo "This file belongs only to builder stage" > builder-only.txt

# Stage 2: Final
FROM ubuntu:latest AS final

WORKDIR /app

# Copy only message.txt from builder
COPY --from=builder /app/message.txt .

CMD ["cat", "message.txt"]


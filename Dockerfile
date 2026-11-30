#Build stage
FROM ubuntu:latest AS builder

WORKDIR /app

RUN echo "Multistage build is successfull" > message.txt

#Stage 2
FROM ubuntu:latest AS final

WORKDIR /app

COPY --from=builder /app/message.txt .

CMD ["cat","message.txt"]


#!/usr/bin/env bash

# Demo: multi-output op with a nested object, markers, and the `port` primitive.
@operation.deploy() {
    @in.string image
    @in.string tag
    @in.port port
    @out.string endpoint
    @out.string status
    @out.string config.image
    @out.string config.tag
    @out.port config.port
    @remote
    @dangerous
    @note "Deploys to the active cluster context"

    @do() {
        local image
        local tag
        local port

        image=$(@in image)
        tag=$(@in tag)
        port=$(@in port)

        @out.string endpoint "https://${image}.svc:${port}"
        @out.string status "deployed"
        @out.object config "$({
            @out.string image "$image"
            @out.string tag "$tag"
            @out.port port "$port"
            @return.out
        })"

        @return.out
    }

    @is-done() {
        return 1
    }
}

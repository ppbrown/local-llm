Some sample prompts to test effectiveness of tuning

# Sample prompt files

* aquarium-mid       - The original spec I started testing with
* aquarium-mid-long  - an expanded spec to supposedly make it easier for opencode
* aquarium-simple    - try the inverse

* multi-task         
    - Split the long one up into seperate tasks for context sake
    - Actvate with "/aquarium", in either opencode, OR claude
    - Agentic config under either .opencode/  or .claude

# My observations

I tried the first ones with varying settings, just so I could experiment with tuning values.

Having the "long" version helped a bit in having more standard results. But typically, the model
would miss a couple of things still

Pulling it down to "simple", just didnt look as good.

I figured: if I were doing it, I would do it incrementally rather than one huge clump. So,
make AI do it the same way. break it down into smaller parts.
Theoretically, Qwen4 35B A3B Q4, with the 128k of context on my rtx4090, should do best with prompts
that are 300-800 words. So I ensured the multi-part tasks stayed within that.

Sure enough, I think the results of the multi-part experiment turned out much nicer.
but... it takes much longer to complete

# use of opencode xhigh

When I tried to run the multi-task challege with opencode and_qwen4 xhigh efort, 
with my default context size of 128k, it bombed out. I had to bump it a little:

    opencode-cli --effort xhigh --ctx 163840

Then it completed successfully
